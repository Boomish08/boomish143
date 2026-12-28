import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notifyloop/data/models/booking_category.dart';
import 'package:notifyloop/data/models/payment.dart';
import 'package:notifyloop/data/models/payment_status.dart';
import 'package:notifyloop/services/backup_service.dart';
import 'package:notifyloop/services/csv_service.dart';

import '../support/test_harness.dart';

void main() {
  final sampleBookings = [
    makeBooking(
      id: 1,
      clientName: 'Aarav & Meera',
      clientPhone: '+91 98765 43210',
      eventTitle: 'Grand Ballroom Wedding',
      category: BookingCategory.wedding,
      eventDate: DateTime(2026, 12, 31),
      dueDate: DateTime(2027, 1, 5),
      totalPrice: 175000,
      notes: 'Stage: 12ft\nGuest lift required',
      createdAt: DateTime(2026, 12, 1, 10, 30),
      updatedAt: DateTime(2026, 12, 20, 18, 5),
      payments: [
        makePayment(
          id: 10,
          bookingId: 1,
          amount: 50000,
          paidOn: DateTime(2026, 12, 1),
          label: Payment.advanceLabel,
          note: null,
          createdAt: DateTime(2026, 12, 1, 10, 30),
        ),
        makePayment(
          id: 11,
          bookingId: 1,
          amount: 25000,
          paidOn: DateTime(2026, 12, 15),
          label: Payment.paymentLabel,
          note: 'UPI ref 8842',
          createdAt: DateTime(2026, 12, 15, 12),
        ),
      ],
    ),
    makeBooking(
      id: 2,
      clientName: 'Nimbus Tech',
      clientPhone: null,
      eventTitle: null,
      category: BookingCategory.corporate,
      eventDate: DateTime(2026, 11, 15),
      dueDate: DateTime(2026, 12, 30),
      totalPrice: 50000,
      notes: '',
      payments: const [],
    ),
  ];

  group('BackupCodec', () {
    test('encodes a versioned, pretty JSON document with nested payments', () {
      final exportedAt = DateTime(2026, 12, 28, 10, 15, 30);
      final encoded = BackupCodec.encode(
        sampleBookings,
        exportedAt: exportedAt,
      );
      expect(encoded, contains('\n  "schemaVersion": 1'));

      final json = jsonDecode(encoded) as Map<String, dynamic>;
      expect(json['app'], 'Notifyloop');
      expect(json['schemaVersion'], 1);
      expect(json['exportedAt'], exportedAt.toIso8601String());
      final bookings = json['bookings'] as List<dynamic>;
      expect(bookings, hasLength(2));
      final first = bookings.first as Map<String, dynamic>;
      expect(first['id'], 1);
      expect(first['clientName'], 'Aarav & Meera');
      expect(first['category'], 'wedding');
      expect(first['eventDate'], '2026-12-31');
      expect(first['dueDate'], '2027-01-05');
      expect(first['totalPrice'], 175000);
      final payments = first['payments'] as List<dynamic>;
      expect(payments, hasLength(2));
      expect((payments.first as Map)['label'], Payment.advanceLabel);
      expect((payments.first as Map)['paidOn'], '2026-12-01');
    });

    test('round-trips bookings and payments without data loss', () {
      final exportedAt = DateTime(2026, 12, 28, 10, 15, 30);
      final encoded = BackupCodec.encode(
        sampleBookings,
        exportedAt: exportedAt,
      );
      final decoded = BackupCodec.decode(encoded);

      expect(decoded.schemaVersion, 1);
      expect(decoded.exportedAt, exportedAt);
      expect(decoded.bookingCount, 2);
      expect(decoded.paymentCount, 2);

      final first = decoded.bookings.first;
      expect(first.id, 1);
      expect(first.clientName, 'Aarav & Meera');
      expect(first.clientPhone, '+91 98765 43210');
      expect(first.eventTitle, 'Grand Ballroom Wedding');
      expect(first.category, BookingCategory.wedding);
      expect(first.eventDate, DateTime(2026, 12, 31));
      expect(first.dueDate, DateTime(2027, 1, 5));
      expect(first.totalPrice, 175000);
      expect(first.notes, 'Stage: 12ft\nGuest lift required');
      expect(first.createdAt, DateTime(2026, 12, 1, 10, 30));
      expect(first.updatedAt, DateTime(2026, 12, 20, 18, 5));
      expect(first.payments, hasLength(2));
      expect(first.totalPaid, 75000);
      expect(first.remainingBalance, 100000);
      expect(first.payments.last.note, 'UPI ref 8842');

      final second = decoded.bookings[1];
      expect(second.clientPhone, isNull);
      expect(second.eventTitle, isNull);
      expect(second.category, BookingCategory.corporate);
      expect(second.payments, isEmpty);
      expect(second.remainingBalance, 50000);
    });

    test('empty ledger encodes and decodes cleanly', () {
      final encoded = BackupCodec.encode(
        const [],
        exportedAt: DateTime(2026, 12, 28),
      );
      final decoded = BackupCodec.decode(encoded);
      expect(decoded.bookingCount, 0);
      expect(decoded.paymentCount, 0);
    });

    Map<String, dynamic> validJson() => jsonDecode(
      BackupCodec.encode(sampleBookings, exportedAt: DateTime(2026, 12, 28)),
    ) as Map<String, dynamic>;

    Matcher throwsFormatMessage(String fragment) => throwsA(
      isA<BackupFormatException>().having(
        (e) => e.message,
        'message',
        contains(fragment),
      ),
    );

    test('rejects malformed or foreign files', () {
      expect(
        () => BackupCodec.decode('not json {'),
        throwsFormatMessage('not valid JSON'),
      );
      expect(
        () => BackupCodec.decode('[]'),
        throwsFormatMessage('expected format'),
      );
      expect(
        () => BackupCodec.decode('"hello"'),
        throwsFormatMessage('expected format'),
      );

      final wrongApp = validJson()..['app'] = 'OtherApp';
      expect(
        () => BackupCodec.decode(jsonEncode(wrongApp)),
        throwsFormatMessage('not created by Notifyloop'),
      );

      final missingVersion = validJson()..remove('schemaVersion');
      expect(
        () => BackupCodec.decode(jsonEncode(missingVersion)),
        throwsFormatMessage('version'),
      );

      final futureVersion = validJson()..['schemaVersion'] = 2;
      expect(
        () => BackupCodec.decode(jsonEncode(futureVersion)),
        throwsFormatMessage('version'),
      );

      final stringVersion = validJson()..['schemaVersion'] = '1';
      expect(
        () => BackupCodec.decode(jsonEncode(stringVersion)),
        throwsFormatMessage('version'),
      );

      final badExport = validJson()..['exportedAt'] = 'yesterday';
      expect(
        () => BackupCodec.decode(jsonEncode(badExport)),
        throwsFormatMessage('export date'),
      );

      final missingBookings = validJson()..remove('bookings');
      expect(
        () => BackupCodec.decode(jsonEncode(missingBookings)),
        throwsFormatMessage('bookings list'),
      );
    });

    test('rejects invalid booking fields', () {
      Map<String, dynamic> withBooking(
        void Function(Map<String, dynamic> b) mutate,
      ) {
        final json = validJson();
        final booking = (json['bookings'] as List)[0] as Map<String, dynamic>;
        mutate(booking);
        return json;
      }

      expect(
        () => BackupCodec.decode(
          jsonEncode(
            withBooking(
              (b) => (b['payments'] as List).add({
                ...((b['payments'] as List)[0] as Map),
                'id': 10,
                'bookingId': 2,
              }),
            ),
          ),
        ),
        throwsFormatMessage('duplicate payment id'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withBooking((b) => b['clientName'] = '   ')),
        ),
        throwsFormatMessage('client name'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withBooking((b) => b['category'] = 'festival')),
        ),
        throwsFormatMessage('unknown booking category'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withBooking((b) => b['eventDate'] = '2026-02-30')),
        ),
        throwsFormatMessage('booking 1 event date'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withBooking((b) => b['eventDate'] = '31-12-2026')),
        ),
        throwsFormatMessage('booking 1 event date'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withBooking((b) => b['totalPrice'] = 0)),
        ),
        throwsFormatMessage('total price'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withBooking((b) => b['totalPrice'] = -5)),
        ),
        throwsFormatMessage('total price'),
      );
      expect(
        () => BackupCodec.decode(jsonEncode(withBooking((b) => b['id'] = 0))),
        throwsFormatMessage('booking 1 id'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withBooking((b) => b['payments'] = 'none')),
        ),
        throwsFormatMessage('missing payments'),
      );
      expect(
        () =>
            BackupCodec.decode(jsonEncode(withBooking((b) => b['notes'] = 42))),
        throwsFormatMessage('notes'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withBooking((b) => b['createdAt'] = 'nope')),
        ),
        throwsFormatMessage('creation date'),
      );

      final duplicateBooking = validJson();
      final list = duplicateBooking['bookings'] as List;
      list.add({...(list[0] as Map), 'payments': []});
      expect(
        () => BackupCodec.decode(jsonEncode(duplicateBooking)),
        throwsFormatMessage('duplicate booking id'),
      );
    });

    test('rejects payment inconsistencies', () {
      Map<String, dynamic> withPayment(
        void Function(Map<String, dynamic> p, Map<String, dynamic> b) mutate,
      ) {
        final json = validJson();
        final booking = (json['bookings'] as List)[0] as Map<String, dynamic>;
        final payment =
            (booking['payments'] as List)[0] as Map<String, dynamic>;
        mutate(payment, booking);
        return json;
      }

      expect(
        () => BackupCodec.decode(
          jsonEncode(withPayment((p, b) => p['bookingId'] = 2)),
        ),
        throwsFormatMessage('different booking'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withPayment((p, b) => p['amount'] = 0)),
        ),
        throwsFormatMessage('amount'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withPayment((p, b) => p['paidOn'] = '2026-13-01')),
        ),
        throwsFormatMessage('payment 1 date'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withPayment((p, b) => p['label'] = '')),
        ),
        throwsFormatMessage('label'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(
            withPayment((p, b) {
              p['amount'] = 160000; // 160000 + 25000 = 185000 > total 175000
            }),
          ),
        ),
        throwsFormatMessage('exceed its total price'),
      );
      expect(
        () => BackupCodec.decode(
          jsonEncode(withPayment((p, b) => p['id'] = null)),
        ),
        throwsFormatMessage('payment 1 id'),
      );
    });
  });

  group('CsvCodec', () {
    test('escapes commas, quotes and newlines per RFC 4180', () {
      expect(CsvCodec.escape('plain'), 'plain');
      expect(CsvCodec.escape('a,b'), '"a,b"');
      expect(CsvCodec.escape('say "hi"'), '"say ""hi"""');
      expect(CsvCodec.escape('line1\nline2'), '"line1\nline2"');
      expect(CsvCodec.escape('line1\r\nline2'), '"line1\r\nline2"');
      expect(CsvCodec.escape(null), '');
      expect(CsvCodec.escape(42), '42');
    });

    test(
      'exports BOM, headers, sorted rows, derived balances and payment log',
      () {
        final csv = CsvCodec.encode(
          sampleBookings,
          today: DateTime(2026, 12, 28),
        );
        expect(csv.startsWith('\uFEFF'), isTrue);

        final lines = const LineSplitter().convert(csv.substring(1));
        // Row 0 headers; row 1 corporate (Nov 15); row 2 wedding (Dec 31).
        // The wedding notes contain a newline, so that quoted cell spans two physical lines.
        expect(lines, hasLength(4));
        expect(lines.first, CsvCodec.headers.map(CsvCodec.escape).join(','));

        final corporateRow = lines[1].split(',');
        expect(corporateRow[0], '2');
        expect(corporateRow[1], 'Nimbus Tech');
        expect(corporateRow[2], '');
        expect(corporateRow[4], 'Corporate');
        expect(corporateRow[5], '2026-11-15');
        expect(corporateRow[6], '2026-12-30');
        expect(corporateRow[7], '50000.00');
        expect(corporateRow[8], '0.00');
        expect(corporateRow[9], '0.00');
        expect(corporateRow[10], '50000.00');
        expect(corporateRow[11], PaymentStatus.unpaid.label);
        expect(corporateRow[13], '');

        expect(
          csv,
          contains(
            '1,Aarav & Meera,+91 98765 43210,Grand Ballroom Wedding,Wedding,',
          ),
        );
        expect(
          csv,
          contains(
            ',2026-12-31,2027-01-05,175000.00,50000.00,75000.00,100000.00,Partially Paid,',
          ),
        );
        expect(csv, contains('"Stage: 12ft\nGuest lift required"'));
        expect(
          csv,
          contains(
            ',2026-12-01 | Advance payment | 50000.00 ; 2026-12-15 | Payment | 25000.00 | UPI ref 8842',
          ),
        );
      },
    );

    test('uses the injected today for overdue and paid statuses', () {
      final booking = makeBooking(
        id: 9,
        clientName: 'Late Larry',
        totalPrice: 5000,
        payments: [],
        eventDate: DateTime(2026, 1, 1),
        dueDate: DateTime(2026, 1, 10),
      );
      final csv = CsvCodec.encode([booking], today: DateTime(2026, 1, 11));
      expect(csv, contains(',Overdue,'));
      final csvBefore = CsvCodec.encode([
        booking,
      ], today: DateTime(2026, 1, 10));
      expect(csvBefore, contains(',Unpaid,'));
    });

    test('escapes client names and notes containing separators', () {
      final booking = makeBooking(
        id: 3,
        clientName: 'Aarav, "The Great", & Co',
        clientPhone: null,
        eventTitle: 'Gala, Night',
        notes: 'Line one,\n"Line two"',
        totalPrice: 1000,
        payments: [],
        eventDate: DateTime(2026, 12, 31),
        dueDate: DateTime(2027, 1, 5),
      );
      final csv = CsvCodec.encode([booking], today: DateTime(2026, 12, 28));
      expect(csv, contains('"Aarav, ""The Great"", & Co"'));
      expect(csv, contains('"Gala, Night"'));
      expect(csv, contains('"Line one,\n""Line two"""'));
      expect(csv, contains(',1000.00,0.00,0.00,1000.00,Unpaid,'));
    });
  });

  group('BackupService & CsvService files', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('notifyloop_files_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    });

    test(
      'createBackup writes a decodable JSON file under Notifyloop/backups',
      () async {
        final shared = <String>[];
        final service = BackupService(
          directoryProvider: () async => tempDir,
          shareFile:
              ({
                required path,
                required subject,
                required text,
                String? mimeType,
              }) async {
                shared.add('$path|$subject|$text|$mimeType');
              },
        );
        final now = DateTime(2026, 12, 28, 10, 15, 30);
        final file = await service.createBackup(sampleBookings, now: now);

        expect(file.fileName, 'notifyloop-backup-20261228-101530.json');
        expect(file.path, contains('Notifyloop'));
        expect(file.path, contains('backups'));
        expect(File(file.path).existsSync(), isTrue);
        expect(file.sizeBytes, await File(file.path).length());
        expect(file.formattedSize, matches(RegExp(r'^\d+(\.\d)? (B|KB|MB)$')));
        expect(
          BackupCodec.decode(await File(file.path).readAsString()).bookingCount,
          2,
        );

        await service.shareBackup(file);
        expect(shared.single, contains('application/json'));
        expect(shared.single, contains('Notifyloop backup'));
        expect(shared.single, contains(file.fileName));
      },
    );

    test(
      'exportCsv writes a UTF-8 CSV file under Notifyloop/exports',
      () async {
        final shared = <String>[];
        final service = CsvService(
          directoryProvider: () async => tempDir,
          shareFile:
              ({
                required path,
                required subject,
                required text,
                String? mimeType,
              }) async {
                shared.add('$path|$subject|$text|$mimeType');
              },
        );
        final now = DateTime(2026, 12, 28, 10, 15, 30);
        final file = await service.exportCsv(sampleBookings, now: now);

        expect(file.fileName, 'notifyloop-bookings-20261228-101530.csv');
        expect(file.path, contains('exports'));
        final bytes = await File(file.path).readAsBytes();
        expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
        final text = utf8.decode(bytes);
        expect(text, contains('Client Name'));
        expect(text, contains('Aarav & Meera'));
        expect(text, contains('2026-12-31'));
        expect(file.sizeBytes, bytes.length);

        await service.shareCsv(file);
        expect(shared.single, contains('text/csv'));
        expect(shared.single, contains('Notifyloop bookings export'));
      },
    );
  });
}
