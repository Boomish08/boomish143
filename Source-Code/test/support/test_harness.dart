import 'dart:io';

import 'package:notifyloop/data/models/booking.dart';
import 'package:notifyloop/data/models/booking_category.dart';
import 'package:notifyloop/data/models/payment.dart';
import 'package:notifyloop/data/models/reminder_preferences.dart';
import 'package:notifyloop/data/repositories/app_database.dart';
import 'package:notifyloop/data/repositories/booking_repository.dart';
import 'package:notifyloop/services/backup_service.dart';
import 'package:notifyloop/services/csv_service.dart';
import 'package:notifyloop/services/notification_service.dart';
import 'package:notifyloop/state/app_controller.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Mutable clock so date-sensitive flows (overdue, reminders, filenames) are
/// fully deterministic in tests.
class TestClock {
  TestClock(this.now);

  DateTime now;

  void advance(Duration duration) => now = now.add(duration);
}

class ShareRecord {
  const ShareRecord({
    required this.kind,
    required this.path,
    required this.subject,
    required this.text,
    required this.mimeType,
  });

  final String kind;
  final String path;
  final String subject;
  final String text;
  final String? mimeType;
}

/// In-memory replacement for the Android notification plugin.
class FakeNotificationGateway implements NotificationGateway {
  bool initialized = false;
  bool enabled = true;
  bool grantOnRequest = true;
  int requestCount = 0;
  int testNotificationCount = 0;
  int syncCount = 0;
  int openSettingsCount = 0;
  List<Booking> lastSyncBookings = const [];
  ReminderPreferences? lastSyncPreferences;

  Object? initializeError;
  Object? syncError;
  Object? requestError;
  Object? testNotificationError;
  Object? openSettingsError;
  Object? notificationsEnabledError;

  @override
  Future<void> initialize() async {
    if (initializeError != null) throw initializeError!;
    initialized = true;
  }

  @override
  Future<void> syncReminders({
    required List<Booking> bookings,
    required ReminderPreferences preferences,
  }) async {
    syncCount++;
    if (syncError != null) throw syncError!;
    lastSyncBookings = [...bookings];
    lastSyncPreferences = preferences;
  }

  @override
  Future<bool> notificationsEnabled() async {
    if (notificationsEnabledError != null) throw notificationsEnabledError!;
    return enabled;
  }

  @override
  Future<bool> requestPermission() async {
    requestCount++;
    if (requestError != null) throw requestError!;
    if (grantOnRequest) enabled = true;
    return enabled;
  }

  @override
  Future<void> showTestNotification() async {
    testNotificationCount++;
    if (testNotificationError != null) throw testNotificationError!;
  }

  @override
  Future<void> openSystemSettings() async {
    openSettingsCount++;
    if (openSettingsError != null) throw openSettingsError!;
  }
}

/// Simulates a device where SQLite cannot be opened.
class _FailingDatabaseFactory implements DatabaseFactory {
  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    throw StateError('SQLite is unavailable in this test.');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Backup service whose file picker is replaced by a controllable callback.
class _TestBackupService extends BackupService {
  _TestBackupService({
    required super.directoryProvider,
    required super.shareFile,
    required this.onPick,
  });

  final Future<BackupPayload?> Function() onPick;

  @override
  Future<BackupPayload?> pickBackup() => onPick();
}

/// Full production stack (SQLite through FFI, repository, controller, backup
/// and CSV services) wired to fakes and a temporary directory.
class TestHarness {
  TestHarness._({
    required this.tempDir,
    required this.database,
    required this.repository,
    required this.notifications,
    required this.clock,
    required this.controller,
    required this.shared,
    required this.pickBackupHandler,
  });

  final Directory tempDir;
  final AppDatabase database;
  final BookingRepository repository;
  final FakeNotificationGateway notifications;
  final TestClock clock;
  final AppController controller;
  final List<ShareRecord> shared;

  /// Set this to control what [AppController.pickBackupFile] returns.
  Future<BackupPayload?> Function() pickBackupHandler;

  static Future<TestHarness> create({
    DateTime? now,
    bool initialize = true,
    FakeNotificationGateway? notifications,
    Future<BackupPayload?> Function()? pickBackup,
    bool failToOpen = false,
  }) async {
    sqfliteFfiInit();
    // Synchronous directory creation keeps widget tests working under
    // FakeAsync, where real asynchronous file I/O would never complete.
    final tempDir = Directory.systemTemp.createTempSync('notifyloop_test_');
    // The no-isolate factory keeps SQLite responses on the same event loop,
    // which lets widget tests drive real database calls under FakeAsync.
    // An in-memory database also avoids the async file probe during open().
    final database = AppDatabase(
      path: failToOpen
          ? p.join(tempDir.path, 'unreachable.db')
          : inMemoryDatabasePath,
      factory: failToOpen
          ? _FailingDatabaseFactory()
          : databaseFactoryFfiNoIsolate,
    );
    final repository = BookingRepository(database);
    final clock = TestClock(now ?? DateTime(2026, 12, 28, 10));
    final gateway = notifications ?? FakeNotificationGateway();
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

    late final TestHarness harness;
    final backupService = _TestBackupService(
      directoryProvider: () async => tempDir,
      shareFile: ({required path, required subject, required text, mimeType}) =>
          recordShare(
            kind: 'backup',
            path: path,
            subject: subject,
            text: text,
            mimeType: mimeType,
          ),
      // Read through the harness field so tests can swap the handler after
      // creation (used to simulate picked backup files and errors).
      onPick: () => harness.pickBackupHandler(),
    );
    final csvService = CsvService(
      directoryProvider: () async => tempDir,
      shareFile: ({required path, required subject, required text, mimeType}) =>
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
      backupService: backupService,
      csvService: csvService,
      clock: () => clock.now,
    );
    if (initialize) {
      await controller.initialize();
      // Let the fire-and-forget reminder sync started by initialize() finish.
      // A microtask yield works in both plain tests and widget tests, where
      // timers (unlike microtasks) only fire when the tester pumps.
      await Future<void>.microtask(() {});
    }

    harness = TestHarness._(
      tempDir: tempDir,
      database: database,
      repository: repository,
      notifications: gateway,
      clock: clock,
      controller: controller,
      shared: shared,
      pickBackupHandler: pickBackup ?? () async => null,
    );
    return harness;
  }

  bool _disposed = false;

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    controller.dispose();
    await database.close();
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {
      // Best-effort cleanup on Windows where SQLite files can linger briefly.
    }
  }
}

Booking makeBooking({
  int? id,
  String clientName = 'Aarav & Meera',
  String? clientPhone = '+91 98765 43210',
  String? eventTitle = 'Grand Ballroom Wedding',
  BookingCategory category = BookingCategory.wedding,
  DateTime? eventDate,
  DateTime? dueDate,
  double totalPrice = 100000,
  String notes = '',
  List<Payment> payments = const [],
  DateTime? createdAt,
  DateTime? updatedAt,
}) {
  final created = createdAt ?? DateTime(2026, 12, 1, 10);
  return Booking(
    id: id,
    clientName: clientName,
    clientPhone: clientPhone,
    eventTitle: eventTitle,
    category: category,
    eventDate: eventDate ?? DateTime(2026, 12, 31),
    dueDate: dueDate ?? DateTime(2027, 1, 5),
    totalPrice: totalPrice,
    notes: notes,
    createdAt: created,
    updatedAt: updatedAt ?? created,
    payments: payments,
  );
}

Payment makePayment({
  int? id,
  int bookingId = 1,
  required double amount,
  DateTime? paidOn,
  String label = Payment.paymentLabel,
  String? note,
  DateTime? createdAt,
}) {
  final when = paidOn ?? DateTime(2026, 12, 20);
  return Payment(
    id: id,
    bookingId: bookingId,
    amount: amount,
    paidOn: when,
    label: label,
    note: note,
    createdAt: createdAt ?? when,
  );
}
