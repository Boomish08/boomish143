import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../core/utils/date_x.dart';
import '../core/utils/formatters.dart';
import '../data/models/booking.dart';
import '../data/repositories/booking_repository.dart';
import '../services/backup_service.dart';
import '../services/csv_service.dart';
import '../services/file_share.dart';
import '../services/notification_service.dart';
import '../data/models/reminder_preferences.dart';

class PaymentValidationException implements Exception {
  const PaymentValidationException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Single source of truth for bookings, settings and reminder scheduling.
class AppController extends ChangeNotifier {
  AppController({
    required this._repository,
    required this._notifications,
    required this._backupService,
    required this._csvService,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final BookingRepository _repository;
  final NotificationGateway _notifications;
  final BackupService _backupService;
  final CsvService _csvService;
  final DateTime Function() _now;

  List<Booking> _bookings = const [];
  ReminderPreferences _reminders = ReminderPreferences.defaults;
  bool _onboardingComplete = false;
  DateTime? _lastBackupAt;
  String? _lastBackupPath;

  bool _initialized = false;
  Object? _initializationError;

  bool _notificationsReady = false;
  bool _notificationsAllowed = false;
  String? _notificationError;

  Future<void> _syncQueue = Future<void>.value();
  bool _disposed = false;

  // ---------------------------------------------------------------------------
  // Read-only state
  // ---------------------------------------------------------------------------

  bool get initialized => _initialized;
  Object? get initializationError => _initializationError;

  UnmodifiableListView<Booking> get bookings => UnmodifiableListView(_bookings);
  ReminderPreferences get reminders => _reminders;
  bool get onboardingComplete => _onboardingComplete;
  DateTime? get lastBackupAt => _lastBackupAt;
  String? get lastBackupPath => _lastBackupPath;

  bool get notificationsReady => _notificationsReady;
  bool get notificationsAllowed => _notificationsAllowed;
  String? get notificationError => _notificationError;

  DateTime get now => _now();
  DateTime get today => _now().dateOnly;

  Booking? findBooking(int id) {
    for (final booking in _bookings) {
      if (booking.id == id) return booking;
    }
    return null;
  }

  int get totalBookings => _bookings.length;

  List<Booking> get upcomingEvents {
    final t = today;
    final list = _bookings
        .where((booking) => !booking.eventDate.isBefore(t))
        .toList();
    list.sort((a, b) {
      final byDate = a.eventDate.compareTo(b.eventDate);
      return byDate != 0 ? byDate : (a.id ?? 0).compareTo(b.id ?? 0);
    });
    return list;
  }

  List<Booking> get openDeadlines {
    final list = _bookings.where((booking) => !booking.isFullyPaid).toList();
    list.sort((a, b) {
      final byDue = a.dueDate.compareTo(b.dueDate);
      if (byDue != 0) return byDue;
      final byEvent = a.eventDate.compareTo(b.eventDate);
      return byEvent != 0 ? byEvent : (a.id ?? 0).compareTo(b.id ?? 0);
    });
    return list;
  }

  double get totalValue => roundMoney(
    _bookings.fold<double>(0, (total, booking) => total + booking.totalPrice),
  );

  double get totalCollected => roundMoney(
    _bookings.fold<double>(0, (total, booking) => total + booking.totalPaid),
  );

  double get totalOutstanding => roundMoney(
    _bookings.fold<double>(
      0,
      (total, booking) => total + booking.remainingBalance,
    ),
  );

  double get collectionRate =>
      totalValue <= 0 ? 0 : (totalCollected / totalValue).clamp(0.0, 1.0);

  int get overdueCount {
    final t = today;
    return _bookings
        .where((booking) => !booking.isFullyPaid && booking.dueDate.isBefore(t))
        .length;
  }

  /// Bookings matching [filter]: upcoming first (soonest), then past (latest).
  List<Booking> filteredBookings(BookingFilter filter) {
    final t = today;
    final matches = _bookings
        .where((booking) => filter.matches(booking, t))
        .toList();
    matches.sort((a, b) {
      final aUpcoming = !a.eventDate.isBefore(t);
      final bUpcoming = !b.eventDate.isBefore(t);
      if (aUpcoming != bUpcoming) return aUpcoming ? -1 : 1;
      final byDate = aUpcoming
          ? a.eventDate.compareTo(b.eventDate)
          : b.eventDate.compareTo(a.eventDate);
      if (byDate != 0) return byDate;
      return (b.id ?? 0).compareTo(a.id ?? 0);
    });
    return matches;
  }

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  /// Loads SQLite data and prepares notifications. Throws only when local data
  /// cannot be opened, so the splash screen can offer a retry.
  Future<void> initialize() async {
    if (_initialized) return;
    _initializationError = null;

    try {
      final results = await Future.wait([
        _repository.getAllBookings(),
        _repository.readSettings(),
      ]);
      _bookings = results[0] as List<Booking>;
      _applySettings(results[1] as Map<String, String>);
    } catch (error) {
      _initializationError = error;
      _safeNotify();
      rethrow;
    }

    try {
      await _notifications.initialize();
      _notificationsReady = true;
      _notificationsAllowed = await _notifications.notificationsEnabled();
      _notificationError = null;
    } catch (_) {
      _notificationsReady = false;
      _notificationsAllowed = false;
      _notificationError =
          'Local notifications could not be started on this device.';
    }

    _initialized = true;
    _safeNotify();
    unawaited(_enqueueReminderSync());
  }

  void _applySettings(Map<String, String> settings) {
    _reminders = ReminderPreferences.fromSettings(settings);
    _onboardingComplete = settings['onboarding_complete'] == '1';
    _lastBackupAt = DateTime.tryParse(settings['last_backup_at'] ?? '');
    _lastBackupPath = settings['last_backup_path'];
  }

  Future<void> _reloadFromDb() async {
    _bookings = await _repository.getAllBookings();
  }

  /// Re-reads SQLite and re-checks notification permission (pull-to-refresh).
  Future<void> refresh() async {
    await _reloadFromDb();
    _safeNotify();
    await refreshNotificationState();
    await _enqueueReminderSync();
  }

  Future<void> _reloadAndResync() async {
    await _reloadFromDb();
    _safeNotify();
    await _enqueueReminderSync();
  }

  // ---------------------------------------------------------------------------
  // Booking mutations
  // ---------------------------------------------------------------------------

  Future<int> addBooking({
    required Booking booking,
    required double advancePayment,
  }) async {
    _validateBookingFields(booking);
    final advance = roundMoney(advancePayment);
    if (advance < 0) {
      throw const BookingValidationException(
        'Advance payment cannot be negative.',
      );
    }
    if (advance > roundMoney(booking.totalPrice) + kMoneyEpsilon) {
      throw const BookingValidationException(
        'Advance payment cannot be more than the total price.',
      );
    }

    final now = _now();
    final toCreate = _normalizeBooking(booking)
        .copyWith(createdAt: now, updatedAt: now, payments: const []);

    final id = await _repository.createBooking(
      booking: toCreate,
      advanceAmount: advance,
    );
    await _reloadAndResync();
    return id;
  }

  Future<void> updateBooking(Booking booking) async {
    final id = booking.id;
    if (id == null) {
      throw const BookingValidationException('This booking cannot be updated.');
    }
    final existing = findBooking(id);
    if (existing == null) {
      throw const BookingNotFoundException();
    }
    _validateBookingFields(booking);

    final newTotal = roundMoney(booking.totalPrice);
    if (newTotal + kMoneyEpsilon < existing.totalPaid) {
      throw BookingValidationException(
        'Total price cannot be less than ${AppFormatters.currency(existing.totalPaid)} already received.',
      );
    }

    final toUpdate = _normalizeBooking(booking).copyWith(
      id: id,
      totalPrice: newTotal,
      createdAt: existing.createdAt,
      updatedAt: _now(),
      payments: existing.payments,
    );

    await _repository.updateBooking(toUpdate);
    await _reloadAndResync();
  }

  Future<void> deleteBooking(int id) async {
    await _repository.deleteBooking(id);
    await _reloadAndResync();
  }

  Future<void> addPayment({
    required int bookingId,
    required double amount,
    required DateTime paidOn,
    String? note,
  }) async {
    final booking = findBooking(bookingId);
    if (booking == null) {
      throw const BookingNotFoundException();
    }

    final rounded = roundMoney(amount);
    if (rounded <= 0) {
      throw const PaymentValidationException(
        'Enter a payment amount greater than zero.',
      );
    }
    if (rounded > booking.remainingBalance + kMoneyEpsilon) {
      throw PaymentValidationException(
        'Payment cannot be more than the remaining balance of '
        '${AppFormatters.currency(booking.remainingBalance)}.',
      );
    }
    final date = paidOn.dateOnly;
    if (date.isAfter(today)) {
      throw const PaymentValidationException(
        'The payment date cannot be in the future.',
      );
    }

    await _repository.addPayment(
      bookingId: bookingId,
      amount: rounded,
      paidOn: date,
      note: note,
      createdAt: _now(),
    );
    await _reloadAndResync();
  }

  void _validateBookingFields(Booking booking) {
    if (booking.clientName.trim().isEmpty) {
      throw const BookingValidationException('Client name is required.');
    }
    if (booking.totalPrice <= 0) {
      throw const BookingValidationException(
        'Total price must be greater than zero.',
      );
    }
    if (!booking.totalPrice.isFinite) {
      throw const BookingValidationException('Enter a valid total price.');
    }
  }

  Booking _normalizeBooking(Booking booking) {
    String? clean(String? value) {
      final trimmed = value?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    }

    return booking.copyWith(
      clientName: booking.clientName.trim(),
      clientPhone: clean(booking.clientPhone),
      eventTitle: clean(booking.eventTitle),
      eventDate: booking.eventDate.dateOnly,
      dueDate: booking.dueDate.dateOnly,
      totalPrice: roundMoney(booking.totalPrice),
      notes: booking.notes.trim(),
    );
  }

  // ---------------------------------------------------------------------------
  // Onboarding & preferences
  // ---------------------------------------------------------------------------

  Future<void> completeOnboarding() async {
    if (_onboardingComplete) return;
    await _repository.writeSettings({'onboarding_complete': '1'});
    _onboardingComplete = true;
    _safeNotify();
  }

  /// Lets the user replay the tour from Settings without losing any data.
  Future<void> reopenOnboarding() async {
    await _repository.writeSettings({'onboarding_complete': '0'});
    _onboardingComplete = false;
    _safeNotify();
  }

  Future<void> updateReminders(ReminderPreferences preferences) async {
    final previous = _reminders;
    _reminders = preferences;
    _safeNotify();
    try {
      await _repository.writeSettings(preferences.toSettingsMap());
    } catch (_) {
      _reminders = previous;
      _safeNotify();
      rethrow;
    }
    await _enqueueReminderSync();
  }

  Future<bool> requestNotificationPermission() async {
    if (!_notificationsReady) {
      _notificationError = 'Notifications are not available on this device.';
      _safeNotify();
      return false;
    }
    try {
      final requested = await _notifications.requestPermission();
      final enabled = requested || await _notifications.notificationsEnabled();
      _notificationsAllowed = enabled;
      _notificationError = enabled ? null : 'Notification permission is off. Allow it in system settings to receive reminders.';
      _safeNotify();
      if (enabled) await _enqueueReminderSync();
      return enabled;
    } catch (_) {
      _notificationError =
          'Could not request notification permission. Please try again.';
      _safeNotify();
      return false;
    }
  }

  /// Re-checks Android's notification permission (e.g. after returning from
  /// system settings or resuming the app).
  Future<void> refreshNotificationState() async {
    if (!_notificationsReady) return;
    try {
      final enabled = await _notifications.notificationsEnabled();
      final changed = enabled != _notificationsAllowed;
      _notificationsAllowed = enabled;
      if (enabled) {
        _notificationError = null;
      } else if (_reminders.enabled && _notificationError == null) {
        _notificationError =
            'Notification permission is off. Allow it in system settings.';
      } else if (!_reminders.enabled) {
        _notificationError = null;
      }
      if (changed || enabled) _safeNotify();
      if (enabled) await _enqueueReminderSync();
    } catch (_) {
      // Keep the previous state when the platform channel is unavailable.
    }
  }

  Future<void> openNotificationSettings() async {
    if (!_notificationsReady) return;
    try {
      await _notifications.openSystemSettings();
      await refreshNotificationState();
    } catch (_) {
      _notificationError =
          'Could not open notification settings on this device.';
      _safeNotify();
    }
  }

  Future<void> sendTestNotification() async {
    if (!_notificationsReady) {
      throw StateError('Notifications are not available on this device.');
    }
    if (!_notificationsAllowed) {
      final granted = await requestNotificationPermission();
      if (!granted) {
        throw StateError('Allow notifications first to send a test reminder.');
      }
    }
    await _notifications.showTestNotification();
  }

  // ---------------------------------------------------------------------------
  // Backup, restore and CSV export
  // ---------------------------------------------------------------------------

  Future<GeneratedFile> createLocalBackup() async {
    final now = _now();
    final file = await _backupService.createBackup(_bookings, now: now);
    _lastBackupAt = now;
    _lastBackupPath = file.path;
    _safeNotify();
    try {
      await _repository.writeSettings({
        'last_backup_at': now.toIso8601String(),
        'last_backup_path': file.path,
      });
    } catch (_) {
      // The backup file itself is already safely written.
    }
    return file;
  }

  Future<void> shareBackup(GeneratedFile file) =>
      _backupService.shareBackup(file);

  Future<GeneratedFile> exportCsv() =>
      _csvService.exportCsv(_bookings, now: _now());

  Future<void> shareCsv(GeneratedFile file) => _csvService.shareCsv(file);

  Future<BackupPayload?> pickBackupFile() => _backupService.pickBackup();

  Future<void> restoreBackup(BackupPayload payload) async {
    await _repository.replaceAll(payload.bookings);
    await _reloadAndResync();
  }

  // ---------------------------------------------------------------------------
  // Reminder scheduling
  // ---------------------------------------------------------------------------

  Future<void> _enqueueReminderSync() {
    _syncQueue = _syncQueue.then((_) => _syncRemindersNow());
    return _syncQueue;
  }

  Future<void> _syncRemindersNow() async {
    if (!_notificationsReady || _disposed) return;
    try {
      await _notifications.syncReminders(
        bookings: _bookings,
        preferences: _reminders,
      );
      if (_notificationError != null && _notificationsAllowed) {
        _notificationError = null;
        _safeNotify();
      }
    } catch (_) {
      const message =
          'Could not schedule reminders. Please check notification settings.';
      if (_notificationError != message) {
        _notificationError = message;
        _safeNotify();
      }
    }
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
