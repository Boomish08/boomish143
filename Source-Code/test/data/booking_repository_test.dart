import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notifyloop/data/models/booking_category.dart';
import 'package:notifyloop/data/models/payment.dart';
import 'package:notifyloop/data/repositories/app_database.dart';
import 'package:notifyloop/data/repositories/booking_repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/test_harness.dart';

void main() {
  late Directory tempDir;
  late AppDatabase database;
  late BookingRepository repository;

  setUp(() async {
    sqfliteFfiInit();
    tempDir = await Directory.systemTemp.createTemp('notifyloop_repo_');
    database = AppDatabase(
      path: p.join(tempDir.path, 'repo_test.db'),
      factory: databaseFactoryFfi,
    );
    repository = BookingRepository(database);
  });

  tearDown(() async {
    await database.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<int> createDraft({
    String clientName = 'Aarav & Meera',
    double total = 100000,
    double advance = 25000,
    DateTime? eventDate,
    DateTime? createdAt,
  }) async {
    final now = createdAt ?? DateTime(2026, 12, 28, 10);
    return repository.createBooking(
      booking: makeBooking(
        clientName: clientName,
        totalPrice: total,
        eventDate: eventDate,
        createdAt: now,
        updatedAt: now,
      ),
      advanceAmount: advance,
    );
  }

  group('createBooking & getAllBookings', () {
    test(
      'creates a booking with an advance payment in the same transaction',
      () async {
        final created = DateTime(2026, 12, 28, 10, 30);
        final id = await createDraft(advance: 25000, createdAt: created);
        expect(id, greaterThan(0));

        final bookings = await repository.getAllBookings();
        expect(bookings, hasLength(1));
        final booking = bookings.single;
        expect(booking.id, id);
        expect(booking.clientName, 'Aarav & Meera');
        expect(booking.category, BookingCategory.wedding);
        expect(booking.totalPaid, 25000);
        expect(booking.remainingBalance, 75000);
        expect(booking.payments, hasLength(1));

        final advance = booking.payments.single;
        expect(advance.id, isNotNull);
        expect(advance.bookingId, id);
        expect(advance.amount, 25000);
        expect(advance.label, Payment.advanceLabel);
        expect(advance.paidOn, DateTime(2026, 12, 28));
        expect(advance.note, isNull);
        expect(advance.createdAt, created);
      },
    );

    test('creates no payment row when there is no advance', () async {
      final id = await createDraft(advance: 0);
      final booking = (await repository.getAllBookings()).single;
      expect(booking.id, id);
      expect(booking.payments, isEmpty);
      expect(booking.totalPaid, 0);
    });

    test('rejects invalid totals and advances', () async {
      Future<int> attempt(double total, double advance) =>
          repository.createBooking(
            booking: makeBooking(totalPrice: total),
            advanceAmount: advance,
          );

      await expectLater(
        attempt(0, 0),
        throwsA(isA<BookingValidationException>()),
      );
      await expectLater(
        attempt(-10, 0),
        throwsA(isA<BookingValidationException>()),
      );
      await expectLater(
        attempt(1000, -1),
        throwsA(isA<BookingValidationException>()),
      );
      await expectLater(
        attempt(1000, 1000.01),
        throwsA(
          isA<BookingValidationException>().having(
            (e) => e.message,
            'message',
            contains('Advance payment cannot be more than'),
          ),
        ),
      );
      expect(await repository.getAllBookings(), isEmpty);
    });

    test('returns bookings ordered by event date then id', () async {
      final first = await createDraft(
        clientName: 'Later Event',
        eventDate: DateTime(2027, 2, 1),
        advance: 0,
      );
      final second = await createDraft(
        clientName: 'Sooner Event',
        eventDate: DateTime(2026, 12, 30),
        advance: 0,
      );
      final third = await createDraft(
        clientName: 'Same Day As Sooner',
        eventDate: DateTime(2026, 12, 30),
        advance: 0,
      );

      final bookings = await repository.getAllBookings();
      expect(bookings.map((b) => b.id), [second, third, first]);
    });

    test('persists optional text fields and categories', () async {
      final now = DateTime(2026, 12, 28, 10);
      await repository.createBooking(
        booking: makeBooking(
          clientName: 'Nimbus Tech',
          clientPhone: null,
          eventTitle: null,
          category: BookingCategory.corporate,
          totalPrice: 50000,
          notes: 'Two stages',
          createdAt: now,
          updatedAt: now,
        ),
        advanceAmount: 0,
      );
      final booking = (await repository.getAllBookings()).single;
      expect(booking.clientPhone, isNull);
      expect(booking.eventTitle, isNull);
      expect(booking.category, BookingCategory.corporate);
      expect(booking.notes, 'Two stages');
      expect(booking.eventDate, DateTime(2026, 12, 31));
      expect(booking.dueDate, DateTime(2027, 1, 5));
    });
  });

  group('addPayment', () {
    test('records partial and final payments and trims notes', () async {
      final id = await createDraft(total: 10000, advance: 2000);
      final created = DateTime(2026, 12, 29, 11);

      await repository.addPayment(
        bookingId: id,
        amount: 3000,
        paidOn: DateTime(2026, 12, 28, 15, 20),
        note: '  UPI ref 42  ',
        createdAt: created,
      );
      var booking = (await repository.getAllBookings()).single;
      expect(booking.totalPaid, 5000);
      expect(booking.remainingBalance, 5000);
      expect(booking.payments, hasLength(2));
      final payment = booking.payments.last;
      expect(payment.amount, 3000);
      expect(payment.label, Payment.paymentLabel);
      expect(payment.paidOn, DateTime(2026, 12, 28));
      expect(payment.note, 'UPI ref 42');
      expect(payment.createdAt, created);
      expect(payment.bookingId, id);

      await repository.addPayment(
        bookingId: id,
        amount: 5000,
        paidOn: DateTime(2026, 12, 29),
        note: '   ',
      );
      booking = (await repository.getAllBookings()).single;
      expect(booking.totalPaid, 10000);
      expect(booking.remainingBalance, 0);
      expect(booking.isFullyPaid, isTrue);
      expect(booking.payments, hasLength(3));
      expect(booking.payments.last.note, isNull);
    });

    test(
      'rejects zero, negative, over-balance and post-settlement payments',
      () async {
        final id = await createDraft(total: 10000, advance: 4000);

        await expectLater(
          repository.addPayment(
            bookingId: id,
            amount: 0,
            paidOn: DateTime(2026, 12, 28),
          ),
          throwsA(isA<PaymentException>()),
        );
        await expectLater(
          repository.addPayment(
            bookingId: id,
            amount: -100,
            paidOn: DateTime(2026, 12, 28),
          ),
          throwsA(isA<PaymentException>()),
        );
        await expectLater(
          repository.addPayment(
            bookingId: id,
            amount: 6000.01,
            paidOn: DateTime(2026, 12, 28),
          ),
          throwsA(
            isA<PaymentException>().having(
              (e) => e.message,
              'message',
              contains('exceeds the remaining balance'),
            ),
          ),
        );

        var booking = (await repository.getAllBookings()).single;
        expect(
          booking.totalPaid,
          4000,
          reason: 'failed payments must not be stored',
        );

        // An exact remaining payment succeeds; anything after that is refused.
        await repository.addPayment(
          bookingId: id,
          amount: 6000,
          paidOn: DateTime(2026, 12, 28),
        );
        await expectLater(
          repository.addPayment(
            bookingId: id,
            amount: 1,
            paidOn: DateTime(2026, 12, 29),
          ),
          throwsA(
            isA<PaymentException>().having(
              (e) => e.message,
              'message',
              contains('already fully paid'),
            ),
          ),
        );
        booking = (await repository.getAllBookings()).single;
        expect(booking.payments, hasLength(2));
      },
    );

    test('throws BookingNotFoundException for missing booking', () async {
      await expectLater(
        repository.addPayment(
          bookingId: 999,
          amount: 100,
          paidOn: DateTime(2026, 12, 28),
        ),
        throwsA(isA<BookingNotFoundException>()),
      );
    });
  });

  group('updateBooking', () {
    test('persists edits while keeping existing payments', () async {
      final id = await createDraft(total: 100000, advance: 25000);
      final original = (await repository.getAllBookings()).single;

      await repository.updateBooking(
        original.copyWith(
          clientName: 'Aarav & Meera Sharma',
          category: BookingCategory.party,
          eventDate: DateTime(2027, 1, 10),
          dueDate: DateTime(2027, 1, 2),
          totalPrice: 120000,
          notes: 'Updated package',
          updatedAt: DateTime(2026, 12, 29, 9),
        ),
      );

      final updated = (await repository.getAllBookings()).single;
      expect(updated.id, id);
      expect(updated.clientName, 'Aarav & Meera Sharma');
      expect(updated.category, BookingCategory.party);
      expect(updated.eventDate, DateTime(2027, 1, 10));
      expect(updated.dueDate, DateTime(2027, 1, 2));
      expect(updated.totalPrice, 120000);
      expect(updated.notes, 'Updated package');
      expect(updated.totalPaid, 25000);
      expect(updated.payments, hasLength(1));
      expect(updated.createdAt, original.createdAt);
      expect(updated.updatedAt, DateTime(2026, 12, 29, 9));
    });

    test('rejects a total below what has already been paid', () async {
      await createDraft(total: 100000, advance: 60000);
      final original = (await repository.getAllBookings()).single;

      await expectLater(
        repository.updateBooking(original.copyWith(totalPrice: 50000)),
        throwsA(
          isA<BookingValidationException>().having(
            (e) => e.message,
            'message',
            contains('less than payments already received'),
          ),
        ),
      );

      final unchanged = (await repository.getAllBookings()).single;
      expect(unchanged.totalPrice, 100000);
      expect(unchanged.clientName, original.clientName);

      // Equal to paid is allowed (booking becomes fully paid).
      await repository.updateBooking(original.copyWith(totalPrice: 60000));
      final settled = (await repository.getAllBookings()).single;
      expect(settled.totalPrice, 60000);
      expect(settled.isFullyPaid, isTrue);
    });

    test('rejects unknown ids, missing ids and invalid totals', () async {
      final id = await createDraft();
      final booking = (await repository.getAllBookings()).single;

      await expectLater(
        repository.updateBooking(booking.copyWith(id: id + 100)),
        throwsA(isA<BookingNotFoundException>()),
      );
      await expectLater(
        repository.updateBooking(booking.copyWith(totalPrice: 0)),
        throwsA(isA<BookingValidationException>()),
      );
      final noId = makeBooking(clientName: 'No id');
      await expectLater(
        repository.updateBooking(noId),
        throwsA(isA<BookingValidationException>()),
      );
    });
  });

  group('deleteBooking', () {
    test('removes the booking and cascades its payments', () async {
      final id = await createDraft(total: 10000, advance: 2000);
      await repository.addPayment(
        bookingId: id,
        amount: 1000,
        paidOn: DateTime(2026, 12, 28),
      );
      final db = await database.database;
      expect((await db.query('payments')).length, 2);

      await repository.deleteBooking(id);
      expect(await repository.getAllBookings(), isEmpty);
      expect(await db.query('payments'), isEmpty);

      await expectLater(
        repository.deleteBooking(id),
        throwsA(isA<BookingNotFoundException>()),
      );
    });
  });

  group('replaceAll', () {
    test(
      'replaces the whole ledger atomically, preserving ids and settings',
      () async {
        await createDraft(clientName: 'Old booking 1', advance: 5000);
        await createDraft(clientName: 'Old booking 2', advance: 10000);
        await repository.writeSettings({'onboarding_complete': '1'});
        final oldCreated = DateTime(2026, 12, 1, 9);
        final newBookings = [
          makeBooking(
            id: 10,
            clientName: 'Restored One',
            category: BookingCategory.birthday,
            eventDate: DateTime(2027, 1, 20),
            dueDate: DateTime(2027, 1, 10),
            totalPrice: 50000,
            createdAt: oldCreated,
            payments: [
              makePayment(
                id: 100,
                bookingId: 10,
                amount: 10000,
                label: Payment.advanceLabel,
                paidOn: DateTime(2026, 12, 2),
                createdAt: oldCreated,
              ),
              makePayment(
                id: 101,
                bookingId: 10,
                amount: 5000,
                note: 'Cash',
                paidOn: DateTime(2026, 12, 15),
                createdAt: DateTime(2026, 12, 15),
              ),
            ],
          ),
          makeBooking(
            id: 20,
            clientName: 'Restored Two',
            category: BookingCategory.other,
            eventDate: DateTime(2027, 2, 1),
            dueDate: DateTime(2027, 1, 25),
            totalPrice: 8000,
            createdAt: oldCreated,
            payments: const [],
          ),
        ];

        await repository.replaceAll(newBookings);

        final restored = await repository.getAllBookings();
        expect(restored, hasLength(2));
        expect(restored.map((b) => b.id), [10, 20]);
        final first = restored.first;
        expect(first.clientName, 'Restored One');
        expect(first.category, BookingCategory.birthday);
        expect(first.totalPaid, 15000);
        expect(first.remainingBalance, 35000);
        expect(first.payments.map((p) => p.id), [100, 101]);
        expect(first.payments.last.note, 'Cash');
        expect(first.createdAt, oldCreated);
        expect(restored.last.payments, isEmpty);
        expect(restored.last.clientName, 'Restored Two');

        final db = await database.database;
        final paymentRows = await db.query('payments', orderBy: 'id ASC');
        expect(paymentRows.map((row) => row['id']), [100, 101]);
        expect(paymentRows.every((row) => row['booking_id'] == 10), isTrue);

        // Settings survive a ledger replacement.
        expect(await repository.readSettings(), {'onboarding_complete': '1'});

        // New autoincrement ids continue after the imported max id.
        final nextId = await createDraft(
          clientName: 'After restore',
          advance: 0,
        );
        expect(nextId, greaterThan(20));

        // Emptying works too.
        await repository.replaceAll(const []);
        expect(await repository.getAllBookings(), isEmpty);
      },
    );

    test(
      'rolls back and keeps current data when a restored booking has no id',
      () async {
        await createDraft(clientName: 'Existing', advance: 1000);
        final existing = (await repository.getAllBookings()).single;

        await expectLater(
          repository.replaceAll([
            makeBooking(id: 50, clientName: 'Imported'),
            makeBooking(id: null, clientName: 'Broken'),
          ]),
          throwsA(isA<BookingValidationException>()),
        );

        final after = await repository.getAllBookings();
        expect(after, hasLength(1));
        expect(after.single.id, existing.id);
        expect(after.single.clientName, 'Existing');
        expect(after.single.totalPaid, 1000);
      },
    );
  });

  group('settings', () {
    test('reads and upserts key/value pairs', () async {
      expect(await repository.readSettings(), isEmpty);

      await repository.writeSettings({'a': '1', 'b': 'two', 'c': '3'});
      expect(await repository.readSettings(), {'a': '1', 'b': 'two', 'c': '3'});

      await repository.writeSettings({'b': 'TWO!', 'd': '4'});
      expect(await repository.readSettings(), {
        'a': '1',
        'b': 'TWO!',
        'c': '3',
        'd': '4',
      });

      await repository.writeSettings({});
      expect((await repository.readSettings()).length, 4);
    });
  });

  group('schema', () {
    test(
      'enables foreign keys and creates the expected tables/indexes',
      () async {
        final db = await database.database;
        expect(
          (await db.rawQuery('PRAGMA foreign_keys')).first.values.first,
          1,
        );
        expect(
          (await db.rawQuery('PRAGMA user_version')).first.values.first,
          1,
        );

        final tables = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
        );
        final names = tables.map((row) => row['name'] as String).toList();
        expect(names, containsAll(['bookings', 'payments', 'settings']));

        final indexes = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_%'",
        );
        expect(
          indexes.map((row) => row['name']),
          containsAll([
            'idx_bookings_event_date',
            'idx_bookings_due_date',
            'idx_payments_booking',
          ]),
        );
      },
    );
  });
}
