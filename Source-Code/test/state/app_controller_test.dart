import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notifyloop/data/models/booking.dart';
import 'package:notifyloop/data/models/booking_category.dart';
import 'package:notifyloop/data/models/payment.dart';
import 'package:notifyloop/data/models/reminder_preferences.dart';
import 'package:notifyloop/data/repositories/app_database.dart';
import 'package:notifyloop/data/repositories/booking_repository.dart';
import 'package:notifyloop/services/backup_service.dart';
import 'package:notifyloop/services/csv_service.dart';
import 'package:notifyloop/state/app_controller.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/test_harness.dart';

Future<void> _flush() => Future<void>.delayed(Duration.zero);

/// Repository whose settings writes always fail, to exercise rollback paths.
class _FailingSettingsRepository extends BookingRepository {
  _FailingSettingsRepository(super.database);

  @override
  Future<void> writeSettings(Map<String, String> values) async {
    throw StateError('disk full');
  }
}

class _StubPickBackupService extends BackupService {
  _StubPickBackupService({this.result, this.error});

  final BackupPayload? result;
  final Object? error;
  int pickCount = 0;

  @override
  Future<BackupPayload?> pickBackup() async {
    pickCount++;
    if (error != null) throw error!;
    return result;
  }
}

void main() {
  group('initialization', () {
    late TestHarness harness;

    tearDown(() async => harness.dispose());

    test(
      'loads settings, marks notifications ready and schedules reminders',
      () async {
        harness = await TestHarness.create();
        final controller = harness.controller;

        expect(controller.initialized, isTrue);
        expect(controller.initializationError, isNull);
        expect(controller.onboardingComplete, isFalse);
        expect(controller.reminders.enabled, isTrue);
        expect(controller.reminders.eventLeadDays, 1);
        expect(controller.reminders.paymentLeadDays, 3);
        expect(controller.reminders.reminderHour, 9);
        expect(controller.notificationsReady, isTrue);
        expect(controller.notificationsAllowed, isTrue);
        expect(controller.notificationError, isNull);
        expect(harness.notifications.initialized, isTrue);
        expect(harness.notifications.syncCount, 1);
        expect(controller.today, DateTime(2026, 12, 28));

        // A second call is a no-op.
        await controller.initialize();
        expect(harness.notifications.syncCount, 1);
      },
    );

    test(
      'restores saved onboarding, reminder and backup metadata on startup',
      () async {
        harness = await TestHarness.create();
        final dir = harness.tempDir;
        sqfliteFfiInit();
        final database = AppDatabase(
          path: p.join(dir.path, 'second.db'),
          factory: databaseFactoryFfi,
        );
        final repository = BookingRepository(database);
        await repository.writeSettings({
          'onboarding_complete': '1',
          'reminders_enabled': '0',
          'event_reminders_enabled': '0',
          'payment_reminders_enabled': '1',
          'event_lead_days': '7',
          'payment_lead_days': '2',
          'reminder_hour': '18',
          'last_backup_at': '2026-12-20T08:30:00.000',
          'last_backup_path': '/backups/old.json',
        });

        final gateway = FakeNotificationGateway();
        final clock = TestClock(DateTime(2026, 12, 28, 10));
        final shared = <ShareRecord>[];
        Future<void> recordShare({
          required String kind,
          required String path,
          required String subject,
          required String text,
          String? mimeType,
        }) async {
          shared.add(
            ShareRecord(
              kind: kind,
              path: path,
              subject: subject,
              text: text,
              mimeType: mimeType,
            ),
          );
        }

        final backup = BackupService(
          directoryProvider: () async => dir,
          shareFile:
              ({required path, required subject, required text, mimeType}) =>
                  recordShare(
                    kind: 'backup',
                    path: path,
                    subject: subject,
                    text: text,
                    mimeType: mimeType,
                  ),
        );
        final csv = CsvService(
          directoryProvider: () async => dir,
          shareFile:
              ({required path, required subject, required text, mimeType}) =>
                  recordShare(
                    kind: 'csv',
                    path: path,
                    subject: subject,
                    text: text,
                    mimeType: mimeType,
                  ),
        );
        final controller = AppController(
          repository: repository,
          notifications: gateway,
          backupService: backup,
          csvService: csv,
          clock: () => clock.now,
        );
        addTearDown(() async {
          controller.dispose();
          await database.close();
        });

        await controller.initialize();
        await _flush();

        expect(controller.onboardingComplete, isTrue);
        expect(controller.reminders.enabled, isFalse);
        expect(controller.reminders.eventReminders, isFalse);
        expect(controller.reminders.paymentReminders, isTrue);
        expect(controller.reminders.eventLeadDays, 7);
        expect(controller.reminders.paymentLeadDays, 2);
        expect(controller.reminders.reminderHour, 18);
        expect(controller.lastBackupAt, DateTime(2026, 12, 20, 8, 30));
        expect(controller.lastBackupPath, '/backups/old.json');
        expect(gateway.syncCount, 1);
      },
    );

    test(
      'ignores invalid saved reminder values and falls back to defaults',
      () async {
        harness = await TestHarness.create();
        final repository = harness.repository;
        await repository.writeSettings({
          'event_lead_days': '99',
          'payment_lead_days': 'nope',
          'reminder_hour': '3',
          'reminders_enabled': 'weird',
        });

        final gateway = FakeNotificationGateway();
        final controller = AppController(
          repository: repository,
          notifications: gateway,
          backupService: BackupService(
            directoryProvider: () async => harness.tempDir,
          ),
          csvService: CsvService(
            directoryProvider: () async => harness.tempDir,
          ),
          clock: () => harness.clock.now,
        );
        addTearDown(controller.dispose);

        await controller.initialize();
        expect(controller.reminders.enabled, isFalse);
        expect(controller.reminders.eventLeadDays, 1);
        expect(controller.reminders.paymentLeadDays, 3);
        expect(controller.reminders.reminderHour, 9);
      },
    );

    test(
      'notification startup failure keeps the app usable and exposes an error',
      () async {
        final gateway = FakeNotificationGateway()
          ..initializeError = Exception('no channel');
        harness = await TestHarness.create(notifications: gateway);
        final controller = harness.controller;

        expect(controller.initialized, isTrue);
        expect(controller.notificationsReady, isFalse);
        expect(controller.notificationsAllowed, isFalse);
        expect(controller.notificationError, contains('could not be started'));
        expect(gateway.syncCount, 0);

        // Booking still works without notifications.
        final id = await controller.addBooking(
          booking: makeBooking(clientName: 'Offline OK'),
          advancePayment: 500,
        );
        expect(id, greaterThan(0));
        expect(controller.totalBookings, 1);
        expect(gateway.syncCount, 0);
      },
    );

    test(
      'rethrows and records initializationError when SQLite cannot be read',
      () async {
        harness = await TestHarness.create();
        final failing = _FailingReadRepository(harness.database);
        final controller = AppController(
          repository: failing,
          notifications: FakeNotificationGateway(),
          backupService: BackupService(
            directoryProvider: () async => harness.tempDir,
          ),
          csvService: CsvService(
            directoryProvider: () async => harness.tempDir,
          ),
        );
        addTearDown(controller.dispose);

        await expectLater(controller.initialize(), throwsA(isA<StateError>()));
        expect(controller.initialized, isFalse);
        expect(controller.initializationError, isA<StateError>());

        failing.fail = false;
        await controller.initialize();
        expect(controller.initialized, isTrue);
        expect(controller.initializationError, isNull);
      },
    );
  });

  group('booking mutations', () {
    late TestHarness harness;

    setUp(() async => harness = await TestHarness.create());
    tearDown(() async => harness.dispose());

    test(
      'addBooking trims fields, records the advance and reschedules reminders',
      () async {
        final controller = harness.controller;
        final id = await controller.addBooking(
          booking: makeBooking(
            clientName: '  Aarav & Meera  ',
            clientPhone: '  +91 98765 43210 ',
            eventTitle: '  Grand Ballroom Wedding ',
            category: BookingCategory.birthday,
            eventDate: DateTime(2026, 12, 31, 15, 45),
            dueDate: DateTime(2027, 1, 5, 8),
            totalPrice: 100000.555,
            notes: '  Stage lights\nSound check  ',
            payments: [makePayment(amount: 999)], // ignored on create
          ),
          advancePayment: 25000.126,
        );

        expect(id, greaterThan(0));
        final booking = controller.findBooking(id)!;
        expect(booking.clientName, 'Aarav & Meera');
        expect(booking.clientPhone, '+91 98765 43210');
        expect(booking.eventTitle, 'Grand Ballroom Wedding');
        expect(booking.category, BookingCategory.birthday);
        expect(booking.eventDate, DateTime(2026, 12, 31));
        expect(booking.dueDate, DateTime(2027, 1, 5));
        expect(booking.totalPrice, 100000.56);
        expect(booking.notes, 'Stage lights\nSound check');
        expect(booking.createdAt, harness.clock.now);
        expect(booking.updatedAt, harness.clock.now);
        expect(booking.payments, hasLength(1));
        expect(booking.advancePaid, 25000.13);
        expect(booking.remainingBalance, 75000.43);

        expect(harness.notifications.lastSyncBookings, hasLength(1));
        expect(harness.notifications.lastSyncBookings.single.id, id);
        expect(harness.notifications.lastSyncPreferences, controller.reminders);
      },
    );

    test('addBooking normalizes blank optional fields to null', () async {
      final controller = harness.controller;
      final id = await controller.addBooking(
        booking: makeBooking(
          clientName: '   Minimal Client ',
          clientPhone: '   ',
          eventTitle: '',
          notes: '   ',
        ),
        advancePayment: 0,
      );
      final booking = controller.findBooking(id)!;
      expect(booking.clientName, 'Minimal Client');
      expect(booking.clientPhone, isNull);
      expect(booking.eventTitle, isNull);
      expect(booking.notes, isEmpty);
      expect(booking.payments, isEmpty);
    });

    test('addBooking validates client, total and advance', () async {
      final controller = harness.controller;

      await expectLater(
        controller.addBooking(
          booking: makeBooking(clientName: '   '),
          advancePayment: 0,
        ),
        throwsA(
          isA<BookingValidationException>().having(
            (e) => e.message,
            'message',
            contains('Client name'),
          ),
        ),
      );
      await expectLater(
        controller.addBooking(
          booking: makeBooking(totalPrice: 0),
          advancePayment: 0,
        ),
        throwsA(
          isA<BookingValidationException>().having(
            (e) => e.message,
            'message',
            contains('greater than zero'),
          ),
        ),
      );
      await expectLater(
        controller.addBooking(
          booking: makeBooking(totalPrice: double.infinity),
          advancePayment: 0,
        ),
        throwsA(
          isA<BookingValidationException>().having(
            (e) => e.message,
            'message',
            contains('valid total price'),
          ),
        ),
      );
      await expectLater(
        controller.addBooking(
          booking: makeBooking(totalPrice: 1000),
          advancePayment: -1,
        ),
        throwsA(
          isA<BookingValidationException>().having(
            (e) => e.message,
            'message',
            contains('cannot be negative'),
          ),
        ),
      );
      await expectLater(
        controller.addBooking(
          booking: makeBooking(totalPrice: 1000),
          advancePayment: 1000.01,
        ),
        throwsA(
          isA<BookingValidationException>().having(
            (e) => e.message,
            'message',
            contains('more than the total price'),
          ),
        ),
      );

      expect(controller.totalBookings, 0);
      expect(await harness.repository.getAllBookings(), isEmpty);
      expect(
        harness.notifications.syncCount,
        1,
        reason: 'only the initial sync ran',
      );

      // Advancing exactly the total (after rounding) is allowed.
      final id = await controller.addBooking(
        booking: makeBooking(totalPrice: 1000),
        advancePayment: 1000,
      );
      expect(controller.findBooking(id)!.isFullyPaid, isTrue);
    });

    test(
      'updateBooking edits details, preserves payments and bumps updatedAt',
      () async {
        final controller = harness.controller;
        final id = await controller.addBooking(
          booking: makeBooking(totalPrice: 100000),
          advancePayment: 25000,
        );
        final created = controller.findBooking(id)!.createdAt;

        harness.clock.advance(const Duration(hours: 2));
        final existing = controller.findBooking(id)!;
        await controller.updateBooking(
          existing.copyWith(
            clientName: '  Aarav & Meera Sharma ',
            clientPhone: '   ',
            eventTitle: '  Reception ',
            category: BookingCategory.party,
            eventDate: DateTime(2027, 1, 10, 18),
            dueDate: DateTime(2027, 1, 2),
            totalPrice: 120000,
            notes: '  Extra lighting ',
            createdAt: DateTime(2000, 1, 1), // must be ignored
            payments: const [], // must be ignored
          ),
        );

        final updated = controller.findBooking(id)!;
        expect(updated.clientName, 'Aarav & Meera Sharma');
        expect(updated.clientPhone, isNull);
        expect(updated.eventTitle, 'Reception');
        expect(updated.category, BookingCategory.party);
        expect(updated.eventDate, DateTime(2027, 1, 10));
        expect(updated.dueDate, DateTime(2027, 1, 2));
        expect(updated.totalPrice, 120000);
        expect(updated.notes, 'Extra lighting');
        expect(updated.createdAt, created);
        expect(updated.updatedAt, harness.clock.now);
        expect(updated.payments, hasLength(1));
        expect(updated.totalPaid, 25000);
        expect(
          harness.notifications.lastSyncBookings.single.totalPrice,
          120000,
        );
      },
    );

    test(
      'updateBooking rejects missing, invalid and under-paid edits',
      () async {
        final controller = harness.controller;
        final id = await controller.addBooking(
          booking: makeBooking(totalPrice: 100000),
          advancePayment: 60000,
        );
        final existing = controller.findBooking(id)!;

        await expectLater(
          controller.updateBooking(existing.copyWith(id: 9999)),
          throwsA(isA<BookingNotFoundException>()),
        );
        await expectLater(
          controller.updateBooking(
            makeBooking(
              clientName: 'No id',
              clientPhone: null,
              eventTitle: null,
            ),
          ),
          throwsA(
            isA<BookingValidationException>().having(
              (e) => e.message,
              'message',
              contains('cannot be updated'),
            ),
          ),
        );
        await expectLater(
          controller.updateBooking(existing.copyWith(clientName: '  ')),
          throwsA(isA<BookingValidationException>()),
        );
        await expectLater(
          controller.updateBooking(existing.copyWith(totalPrice: 59999)),
          throwsA(
            isA<BookingValidationException>().having(
              (e) => e.message,
              'message',
              contains('₹60,000'),
            ),
          ),
        );

        final unchanged = controller.findBooking(id)!;
        expect(unchanged.totalPrice, 100000);
        expect(unchanged.clientName, existing.clientName);

        await controller.updateBooking(existing.copyWith(totalPrice: 60000));
        expect(controller.findBooking(id)!.isFullyPaid, isTrue);
      },
    );

    test('deleteBooking removes the booking and reschedules', () async {
      final controller = harness.controller;
      final id = await controller.addBooking(
        booking: makeBooking(clientName: 'To delete'),
        advancePayment: 1000,
      );
      final remainingId = await controller.addBooking(
        booking: makeBooking(clientName: 'To keep'),
        advancePayment: 0,
      );
      final syncsBefore = harness.notifications.syncCount;

      await controller.deleteBooking(id);

      expect(controller.findBooking(id), isNull);
      expect(controller.bookings.map((b) => b.id), [remainingId]);
      expect(await harness.repository.getAllBookings(), hasLength(1));
      expect(harness.notifications.syncCount, syncsBefore + 1);
      expect(harness.notifications.lastSyncBookings, hasLength(1));

      await expectLater(
        controller.deleteBooking(id),
        throwsA(isA<BookingNotFoundException>()),
      );
    });

    test(
      'addPayment validates against balance and future dates, then persists',
      () async {
        final controller = harness.controller;
        final id = await controller.addBooking(
          booking: makeBooking(totalPrice: 10000),
          advancePayment: 2000,
        );

        await expectLater(
          controller.addPayment(
            bookingId: 999,
            amount: 100,
            paidOn: DateTime(2026, 12, 28),
          ),
          throwsA(isA<BookingNotFoundException>()),
        );
        await expectLater(
          controller.addPayment(
            bookingId: id,
            amount: 0,
            paidOn: DateTime(2026, 12, 28),
          ),
          throwsA(isA<PaymentValidationException>()),
        );
        await expectLater(
          controller.addPayment(
            bookingId: id,
            amount: 8000.01,
            paidOn: DateTime(2026, 12, 28),
          ),
          throwsA(
            isA<PaymentValidationException>().having(
              (e) => e.message,
              'message',
              contains('₹8,000'),
            ),
          ),
        );
        await expectLater(
          controller.addPayment(
            bookingId: id,
            amount: 100,
            paidOn: DateTime(2026, 12, 29),
          ),
          throwsA(
            isA<PaymentValidationException>().having(
              (e) => e.message,
              'message',
              contains('future'),
            ),
          ),
        );
        expect(controller.findBooking(id)!.totalPaid, 2000);

        await controller.addPayment(
          bookingId: id,
          amount: 3500.555,
          paidOn: DateTime(2026, 12, 20, 16, 30),
          note: '  UPI ref 8842 ',
        );
        var booking = controller.findBooking(id)!;
        expect(booking.totalPaid, 5500.56);
        expect(booking.remainingBalance, 4499.44);
        final payment = booking.payments.singleWhere((p) => !p.isAdvance);
        expect(payment.amount, 3500.56);
        expect(payment.paidOn, DateTime(2026, 12, 20));
        expect(payment.note, 'UPI ref 8842');
        expect(payment.createdAt, harness.clock.now);
        expect(
          harness.notifications.lastSyncBookings.single.totalPaid,
          5500.56,
        );

        // Payment for today is allowed and settles the booking exactly.
        await controller.addPayment(
          bookingId: id,
          amount: 4499.44,
          paidOn: harness.clock.now,
        );
        booking = controller.findBooking(id)!;
        expect(booking.totalPaid, 10000);
        expect(booking.isFullyPaid, isTrue);
        expect(booking.payments.last.note, isNull);
      },
    );
  });

  group('dashboard aggregates and filters', () {
    late TestHarness harness;

    setUp(() async {
      harness = await TestHarness.create();
      final controller = harness.controller;
      // Wed 30 Dec, partial, upcoming.
      await controller.addBooking(
        booking: makeBooking(
          clientName: 'Aarav & Meera',
          eventDate: DateTime(2026, 12, 30),
          dueDate: DateTime(2027, 1, 5),
          totalPrice: 100000,
        ),
        advancePayment: 25000,
      );
      // 20 Dec, fully paid and past.
      await controller.addBooking(
        booking: makeBooking(
          clientName: 'Past Paid',
          category: BookingCategory.corporate,
          eventDate: DateTime(2026, 12, 20),
          dueDate: DateTime(2026, 12, 25),
          totalPrice: 50000,
        ),
        advancePayment: 50000,
      );
      // 10 Jan, overdue and unpaid.
      await controller.addBooking(
        booking: makeBooking(
          clientName: 'Overdue Co',
          category: BookingCategory.other,
          eventDate: DateTime(2027, 1, 10),
          dueDate: DateTime(2026, 12, 20),
          totalPrice: 30000,
        ),
        advancePayment: 0,
      );
      // Today, partial.
      await controller.addBooking(
        booking: makeBooking(
          clientName: 'Today Party',
          category: BookingCategory.birthday,
          eventDate: DateTime(2026, 12, 28),
          dueDate: DateTime(2026, 12, 28),
          totalPrice: 20000,
        ),
        advancePayment: 5000,
      );
      await _flush();
    });

    tearDown(() async => harness.dispose());

    test('computes totals, collection rate and overdue count', () {
      final c = harness.controller;
      expect(c.totalBookings, 4);
      expect(c.totalValue, 200000);
      expect(c.totalCollected, 80000);
      expect(c.totalOutstanding, 120000);
      expect(c.collectionRate, closeTo(0.4, 1e-9));
      expect(c.overdueCount, 1);
      expect(c.today, DateTime(2026, 12, 28));
    });

    test('collection rate is zero for an empty ledger', () async {
      final empty = await TestHarness.create();
      addTearDown(empty.dispose);
      expect(empty.controller.totalValue, 0);
      expect(empty.controller.collectionRate, 0);
      expect(empty.controller.upcomingEvents, isEmpty);
      expect(empty.controller.openDeadlines, isEmpty);
    });

    test('upcoming events include today and exclude past events, sorted soonest first', () {
      expect(
        harness.controller.upcomingEvents.map((b) => b.clientName).toList(),
        ['Today Party', 'Aarav & Meera', 'Overdue Co'],
      );
    });

    test('open deadlines exclude fully paid bookings and sort by due date', () {
      expect(
        harness.controller.openDeadlines.map((b) => b.clientName).toList(),
        ['Overdue Co', 'Today Party', 'Aarav & Meera'],
      );
    });

    test(
      'filteredBookings orders upcoming soonest first then past latest first',
      () {
        expect(
          harness.controller
              .filteredBookings(const BookingFilter())
              .map((b) => b.clientName)
              .toList(),
          ['Today Party', 'Aarav & Meera', 'Overdue Co', 'Past Paid'],
        );
        expect(
          harness.controller
              .filteredBookings(const BookingFilter(query: 'past'))
              .map((b) => b.clientName)
              .toList(),
          ['Past Paid'],
        );
        expect(
          harness.controller
              .filteredBookings(
                const BookingFilter(category: BookingCategory.other),
              )
              .map((b) => b.clientName)
              .toList(),
          ['Overdue Co'],
        );
      },
    );
  });

  group('onboarding and reminder preferences', () {
    late TestHarness harness;

    setUp(() async => harness = await TestHarness.create());
    tearDown(() async => harness.dispose());

    test('completeOnboarding and reopenOnboarding persist the flag', () async {
      final controller = harness.controller;

      await controller.completeOnboarding();
      expect(controller.onboardingComplete, isTrue);
      expect(
        (await harness.repository.readSettings())['onboarding_complete'],
        '1',
      );

      await controller.reopenOnboarding();
      expect(controller.onboardingComplete, isFalse);
      expect(
        (await harness.repository.readSettings())['onboarding_complete'],
        '0',
      );
    });

    test('updateReminders persists, notifies and reschedules', () async {
      final controller = harness.controller;
      var notifications = 0;
      controller.addListener(() => notifications++);

      final next = controller.reminders.copyWith(
        enabled: true,
        eventReminders: true,
        paymentReminders: false,
        eventLeadDays: 3,
        paymentLeadDays: 7,
        reminderHour: 18,
      );
      await controller.updateReminders(next);

      expect(controller.reminders.eventLeadDays, 3);
      expect(controller.reminders.paymentReminders, isFalse);
      expect(controller.reminders.reminderHour, 18);
      expect(notifications, greaterThanOrEqualTo(1));
      expect(await harness.repository.readSettings(), {
        'reminders_enabled': '1',
        'event_reminders_enabled': '1',
        'payment_reminders_enabled': '0',
        'event_lead_days': '3',
        'payment_lead_days': '7',
        'reminder_hour': '18',
      });
      expect(harness.notifications.lastSyncPreferences, next);
      expect(harness.notifications.syncCount, 2);
    });

    test(
      'updateReminders rolls back in memory when persistence fails',
      () async {
        final failing = _FailingSettingsRepository(harness.database);
        final controller = AppController(
          repository: failing,
          notifications: FakeNotificationGateway(),
          backupService: BackupService(
            directoryProvider: () async => harness.tempDir,
          ),
          csvService: CsvService(
            directoryProvider: () async => harness.tempDir,
          ),
          clock: () => harness.clock.now,
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        final before = controller.reminders;
        await expectLater(
          controller.updateReminders(
            before.copyWith(enabled: false, reminderHour: 18),
          ),
          throwsA(isA<StateError>()),
        );
        expect(controller.reminders.enabled, before.enabled);
        expect(controller.reminders.reminderHour, before.reminderHour);
      },
    );
  });

  group('notification permission and test notification', () {
    late TestHarness harness;

    tearDown(() async => harness.dispose());

    test('requestNotificationPermission grants and reschedules', () async {
      final gateway = FakeNotificationGateway()..enabled = false;
      harness = await TestHarness.create(notifications: gateway);
      final controller = harness.controller;
      expect(controller.notificationsAllowed, isFalse);
      final syncsBefore = gateway.syncCount;

      final granted = await controller.requestNotificationPermission();

      expect(granted, isTrue);
      expect(controller.notificationsAllowed, isTrue);
      expect(controller.notificationError, isNull);
      expect(gateway.requestCount, 1);
      expect(gateway.syncCount, syncsBefore + 1);
    });

    test(
      'requestNotificationPermission denial records an error without syncing',
      () async {
        final gateway = FakeNotificationGateway()
          ..enabled = false
          ..grantOnRequest = false;
        harness = await TestHarness.create(notifications: gateway);
        final controller = harness.controller;
        final syncsBefore = gateway.syncCount;

        final granted = await controller.requestNotificationPermission();

        expect(granted, isFalse);
        expect(controller.notificationsAllowed, isFalse);
        expect(controller.notificationError, contains('permission is off'));
        expect(gateway.syncCount, syncsBefore);
      },
    );

    test('requestNotificationPermission handles plugin exceptions and unavailable plugin', () async {
      final gateway = FakeNotificationGateway()
        ..enabled = false
        ..requestError = Exception('channel died');
      harness = await TestHarness.create(notifications: gateway);
      final controller = harness.controller;

      expect(await controller.requestNotificationPermission(), isFalse);
      expect(controller.notificationError, contains('Could not request'));

      final unavailable = await TestHarness.create(
        notifications: FakeNotificationGateway()
          ..initializeError = Exception('x'),
      );
      addTearDown(unavailable.dispose);
      expect(
        await unavailable.controller.requestNotificationPermission(),
        isFalse,
      );
      expect(
        unavailable.controller.notificationError,
        contains('not available'),
      );
    });

    test('refreshNotificationState tracks permission changes', () async {
      final gateway = FakeNotificationGateway();
      harness = await TestHarness.create(notifications: gateway);
      final controller = harness.controller;

      gateway.enabled = false;
      await controller.refreshNotificationState();
      expect(controller.notificationsAllowed, isFalse);
      expect(controller.notificationError, contains('permission is off'));

      gateway.enabled = true;
      await controller.refreshNotificationState();
      expect(controller.notificationsAllowed, isTrue);
      expect(controller.notificationError, isNull);
    });

    test('refresh re-reads SQLite and refreshes notification state', () async {
      final gateway = FakeNotificationGateway();
      harness = await TestHarness.create(notifications: gateway);
      final controller = harness.controller;

      // Simulate a row written behind the controller's back.
      final id = await harness.repository.createBooking(
        booking: makeBooking(clientName: 'External'),
        advanceAmount: 0,
      );
      expect(controller.findBooking(id), isNull);

      gateway.enabled = false;
      await controller.refresh();

      expect(controller.findBooking(id), isNotNull);
      expect(controller.notificationsAllowed, isFalse);
    });

    test(
      'sendTestNotification checks availability, permission and errors',
      () async {
        final deniedGateway = FakeNotificationGateway()
          ..enabled = false
          ..grantOnRequest = false;
        final denied = await TestHarness.create(notifications: deniedGateway);
        addTearDown(denied.dispose);
        await expectLater(
          denied.controller.sendTestNotification(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('Allow notifications first'),
            ),
          ),
        );
        expect(deniedGateway.testNotificationCount, 0);

        final grantGateway = FakeNotificationGateway()..enabled = false;
        final grant = await TestHarness.create(notifications: grantGateway);
        addTearDown(grant.dispose);
        await grant.controller.sendTestNotification();
        expect(grantGateway.requestCount, 1);
        expect(grantGateway.testNotificationCount, 1);

        final readyGateway = FakeNotificationGateway();
        final ready = await TestHarness.create(notifications: readyGateway);
        addTearDown(ready.dispose);
        await ready.controller.sendTestNotification();
        expect(readyGateway.testNotificationCount, 1);

        readyGateway.testNotificationError = Exception('boom');
        await expectLater(
          ready.controller.sendTestNotification(),
          throwsA(isA<Exception>()),
        );

        final unavailable = await TestHarness.create(
          notifications: FakeNotificationGateway()
            ..initializeError = Exception('x'),
        );
        addTearDown(unavailable.dispose);
        await expectLater(
          unavailable.controller.sendTestNotification(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('not available'),
            ),
          ),
        );
      },
    );

    test(
      'openNotificationSettings calls the gateway and handles failure',
      () async {
        final gateway = FakeNotificationGateway();
        harness = await TestHarness.create(notifications: gateway);
        final controller = harness.controller;

        await controller.openNotificationSettings();
        expect(gateway.openSettingsCount, 1);
        expect(controller.notificationError, isNull);

        harness.notifications.openSettingsError = Exception('no settings');
        await controller.openNotificationSettings();
        expect(
          controller.notificationError,
          contains('Could not open notification settings'),
        );
      },
    );

    test('a failed reminder sync surfaces an error that clears on the next success', () async {
      final gateway = FakeNotificationGateway();
      harness = await TestHarness.create(notifications: gateway);
      final controller = harness.controller;
      expect(controller.notificationError, isNull);

      gateway.syncError = Exception('alarm manager unavailable');
      await controller.refresh();
      expect(
        controller.notificationError,
        contains('Could not schedule reminders'),
      );

      gateway.syncError = null;
      await controller.refresh();
      expect(controller.notificationError, isNull);
    });
  });

  group('backup, restore and CSV', () {
    late TestHarness harness;

    setUp(() async {
      harness = await TestHarness.create();
      await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'Aarav & Meera',
          eventDate: DateTime(2026, 12, 31),
          dueDate: DateTime(2027, 1, 5),
          totalPrice: 100000,
        ),
        advancePayment: 25000,
      );
    });

    tearDown(() async => harness.dispose());

    test(
      'createLocalBackup writes a file, remembers it and persists metadata',
      () async {
        final controller = harness.controller;
        final file = await controller.createLocalBackup();

        expect(file.fileName, 'notifyloop-backup-20261228-100000.json');
        expect(File(file.path).existsSync(), isTrue);
        expect(controller.lastBackupAt, harness.clock.now);
        expect(controller.lastBackupPath, file.path);

        final decoded = BackupCodec.decode(
          await File(file.path).readAsString(),
        );
        expect(decoded.bookingCount, 1);
        expect(decoded.bookings.single.totalPaid, 25000);

        final settings = await harness.repository.readSettings();
        expect(settings['last_backup_at'], harness.clock.now.toIso8601String());
        expect(settings['last_backup_path'], file.path);

        await controller.shareBackup(file);
        final share = harness.shared.single;
        expect(share.kind, 'backup');
        expect(share.path, file.path);
        expect(share.mimeType, 'application/json');
        expect(share.subject, 'Notifyloop backup');
      },
    );

    test('exportCsv writes the ledger and shareCsv delegates to the share callback', () async {
      final controller = harness.controller;
      final file = await controller.exportCsv();

      expect(file.fileName, 'notifyloop-bookings-20261228-100000.csv');
      expect(File(file.path).existsSync(), isTrue);
      final text = await File(file.path).readAsString();
      expect(text, contains('Aarav & Meera'));
      expect(text, contains('75000.00'));

      await controller.shareCsv(file);
      final share = harness.shared.single;
      expect(share.kind, 'csv');
      expect(share.path, file.path);
      expect(share.mimeType, 'text/csv');
      expect(share.subject, 'Notifyloop bookings export');
    });

    test(
      'restoreBackup replaces the ledger and reschedules reminders',
      () async {
        final controller = harness.controller;
        final payload = BackupPayload(
          schemaVersion: 1,
          exportedAt: DateTime(2026, 12, 25, 9),
          bookings: [
            makeBooking(
              id: 40,
              clientName: 'Restored Client',
              category: BookingCategory.corporate,
              eventDate: DateTime(2027, 2, 1),
              dueDate: DateTime(2027, 1, 20),
              totalPrice: 80000,
              payments: [
                makePayment(
                  id: 400,
                  bookingId: 40,
                  amount: 30000,
                  paidOn: DateTime(2026, 12, 10),
                  createdAt: DateTime(2026, 12, 10),
                ),
              ],
            ),
          ],
        );
        final syncsBefore = harness.notifications.syncCount;

        await controller.restoreBackup(payload);

        expect(controller.bookings.map((b) => b.id), [40]);
        final restored = controller.bookings.single;
        expect(restored.clientName, 'Restored Client');
        expect(restored.totalPaid, 30000);
        expect(await harness.repository.getAllBookings(), hasLength(1));
        expect(harness.notifications.syncCount, syncsBefore + 1);
        expect(harness.notifications.lastSyncBookings.single.id, 40);
      },
    );

    test('an empty backup restores to an empty ledger', () async {
      final controller = harness.controller;
      await controller.restoreBackup(
        BackupPayload(
          schemaVersion: 1,
          exportedAt: DateTime(2026, 12, 25),
          bookings: const [],
        ),
      );
      expect(controller.totalBookings, 0);
      expect(await harness.repository.getAllBookings(), isEmpty);
    });
  });

  group('pickBackupFile delegation', () {
    late Directory tempDir;
    late AppDatabase database;
    late AppController controller;
    late _StubPickBackupService stub;

    setUp(() async {
      sqfliteFfiInit();
      tempDir = await Directory.systemTemp.createTemp('notifyloop_pick_');
      database = AppDatabase(
        path: p.join(tempDir.path, 'pick.db'),
        factory: databaseFactoryFfi,
      );
      stub = _StubPickBackupService();
      controller = AppController(
        repository: BookingRepository(database),
        notifications: FakeNotificationGateway(),
        backupService: stub,
        csvService: CsvService(directoryProvider: () async => tempDir),
      );
      await controller.initialize();
    });

    tearDown(() async {
      controller.dispose();
      await database.close();
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    });

    test(
      'returns null when the picker is cancelled and forwards payloads',
      () async {
        expect(await controller.pickBackupFile(), isNull);
        expect(stub.pickCount, 1);

        final payload = BackupPayload(
          schemaVersion: 1,
          exportedAt: DateTime(2026, 12, 28),
          bookings: const [],
        );
        stub = _StubPickBackupService(result: payload);
        final controller2 = AppController(
          repository: BookingRepository(database),
          notifications: FakeNotificationGateway(),
          backupService: stub,
          csvService: CsvService(directoryProvider: () async => tempDir),
        );
        addTearDown(controller2.dispose);
        expect(await controller2.pickBackupFile(), same(payload));

        final bad = _StubPickBackupService(
          error: const BackupFormatException('This file is not valid JSON.'),
        );
        final controller3 = AppController(
          repository: BookingRepository(database),
          notifications: FakeNotificationGateway(),
          backupService: bad,
          csvService: CsvService(directoryProvider: () async => tempDir),
        );
        addTearDown(controller3.dispose);
        await expectLater(
          controller3.pickBackupFile(),
          throwsA(
            isA<BackupFormatException>().having(
              (e) => e.message,
              'message',
              contains('not valid JSON'),
            ),
          ),
        );
      },
    );
  });

  group('localized error helpers', () {
    test('ReminderPreferences labels match UI options', () {
      expect(ReminderPreferences.leadLabel(1), '1 day before');
      expect(ReminderPreferences.leadLabel(3), '3 days before');
      expect(ReminderPreferences.hourLabel(9), '9:00 AM');
      expect(ReminderPreferences.hourLabel(18), '6:00 PM');
      expect(ReminderPreferences.hourLabel(0), '12:00 AM');
      expect(ReminderPreferences.hourLabel(12), '12:00 PM');
      expect(
        const ReminderPreferences().leadSummary,
        'Events 1 day before • Payments 3 days before at 9:00 AM',
      );
      expect(
        const ReminderPreferences(enabled: false).leadSummary,
        'Reminders are paused',
      );
      expect(
        const ReminderPreferences(
          eventReminders: false,
          paymentReminders: false,
        ).leadSummary,
        'No reminder types selected',
      );
    });

    test('Payment model helpers', () {
      expect(Payment.advanceLabel, 'Advance payment');
      expect(Payment.paymentLabel, 'Payment');
      expect(
        makePayment(amount: 100, label: Payment.advanceLabel).isAdvance,
        isTrue,
      );
      expect(makePayment(amount: 100).isAdvance, isFalse);
    });
  });
}

class _FailingReadRepository extends BookingRepository {
  _FailingReadRepository(super.database);

  bool fail = true;

  @override
  Future<List<Booking>> getAllBookings() async {
    if (fail) throw StateError('database is locked');
    return super.getAllBookings();
  }
}
