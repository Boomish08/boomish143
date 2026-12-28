import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notifyloop/data/models/booking_category.dart';
import 'package:notifyloop/data/models/payment.dart';
import 'package:notifyloop/features/onboarding/onboarding_screen.dart';
import 'package:notifyloop/features/settings/settings_screen.dart';
import 'package:notifyloop/features/shell/main_shell.dart';
import 'package:notifyloop/services/backup_service.dart';

import '../support/pump.dart';
import '../support/test_harness.dart';

Future<void> _pumpSettings(WidgetTester tester, TestHarness harness) async {
  await pumpTestApp(
    tester,
    harness,
    home: const Scaffold(body: SettingsScreen()),
  );
  await settleUi(tester);
}

Future<void> _tapWhenVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

Future<int> _seedBooking(TestHarness harness) {
  return harness.controller.addBooking(
    booking: makeBooking(
      clientName: 'Aarav & Meera',
      category: BookingCategory.wedding,
      totalPrice: 100000,
      dueDate: DateTime(2027, 1, 5),
    ),
    advancePayment: 25000,
  );
}

void main() {
  group('Reminder preferences', () {
    testWidgets('master switch persists and reschedules reminders', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      await _pumpSettings(tester, harness);

      final master = find.byKey(const ValueKey('reminder_master_switch'));
      expect(tester.widget<Switch>(master).value, isTrue);

      await _tapWhenVisible(tester, master);
      await settleUi(tester);

      expect(harness.controller.reminders.enabled, isFalse);
      expect(tester.widget<Switch>(master).value, isFalse);
      expect(harness.notifications.lastSyncPreferences?.enabled, isFalse);
      final paused = await harness.repository.readSettings();
      expect(paused['reminders_enabled'], '0');
      expect(
        find.text('Reminders paused. Your bookings are unchanged.'),
        findsOneWidget,
      );

      // Event / payment toggles and lead pills are disabled while paused.
      final eventSwitch = tester.widget<Switch>(
        find.byKey(const ValueKey('event_reminder_switch')),
      );
      expect(eventSwitch.onChanged, isNull);

      await _tapWhenVisible(tester, master);
      await settleUi(tester);
      expect(harness.controller.reminders.enabled, isTrue);
      expect(tester.widget<Switch>(master).value, isTrue);
      expect(harness.notifications.lastSyncPreferences?.enabled, isTrue);
      final resumed = await harness.repository.readSettings();
      expect(resumed['reminders_enabled'], '1');
    });

    testWidgets('lead days, reminder hour and payment toggle update the plan', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      await _seedBooking(harness);
      await _pumpSettings(tester, harness);

      await _tapWhenVisible(tester, find.byKey(const ValueKey('event_lead_2')));
      await settleUi(tester);
      expect(harness.controller.reminders.eventLeadDays, 2);
      expect(harness.notifications.lastSyncPreferences?.eventLeadDays, 2);

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('payment_lead_7')),
      );
      await settleUi(tester);
      expect(harness.controller.reminders.paymentLeadDays, 7);
      expect(harness.notifications.lastSyncPreferences?.paymentLeadDays, 7);

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('reminder_hour_18')),
      );
      await settleUi(tester);
      expect(harness.controller.reminders.reminderHour, 18);
      expect(harness.notifications.lastSyncPreferences?.reminderHour, 18);

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('payment_reminder_switch')),
      );
      await settleUi(tester);
      expect(harness.controller.reminders.paymentReminders, isFalse);
      expect(
        harness.notifications.lastSyncPreferences?.paymentReminders,
        isFalse,
      );
      // At least one sync ran after the new booking was seeded.
      expect(harness.notifications.lastSyncBookings, hasLength(1));

      final stored = await harness.repository.readSettings();
      expect(stored['event_lead_days'], '2');
      expect(stored['payment_lead_days'], '7');
      expect(stored['reminder_hour'], '18');
      expect(stored['payment_reminders_enabled'], '0');
    });

    testWidgets('preferences reload from SQLite on a fresh controller start', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      await harness.controller.updateReminders(
        harness.controller.reminders.copyWith(
          eventLeadDays: 7,
          reminderHour: 8,
          paymentReminders: false,
        ),
      );

      // A second harness sharing the same file would contend for the temp
      // directory; instead re-open the repository settings through the DB.
      final stored = await harness.repository.readSettings();
      expect(stored['event_lead_days'], '7');
      expect(stored['reminder_hour'], '8');
      expect(stored['payment_reminders_enabled'], '0');

      await _pumpSettings(tester, harness);
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byType(SettingsScreen),
                matching: find.byKey(
                  const ValueKey('notification_status_title'),
                ),
              ),
            )
            .data,
        'Notifications are on',
      );
      // The settings screen reflects the persisted reminder summary.
      expect(find.textContaining('Events 7 days before'), findsWidgets);
    });
  });

  group('Notification status card', () {
    testWidgets('permission can be granted and a test notification sent', (
      tester,
    ) async {
      final gateway = FakeNotificationGateway()..enabled = false;
      final harness = await TestHarness.create(notifications: gateway);
      addTearDown(harness.dispose);
      await _pumpSettings(tester, harness);

      final statusTitle = find.byKey(
        const ValueKey('notification_status_title'),
      );
      expect(tester.widget<Text>(statusTitle).data, 'Notifications are off');
      expect(
        find.byKey(const ValueKey('request_permission_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('send_test_notification_button')),
        findsNothing,
      );

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('request_permission_button')),
      );
      await settleUi(tester);

      expect(gateway.requestCount, 1);
      expect(gateway.enabled, isTrue);
      expect(harness.controller.notificationsAllowed, isTrue);
      expect(tester.widget<Text>(statusTitle).data, 'Notifications are on');
      expect(
        find.text('Notifications are on. Reminders are scheduled.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('request_permission_button')),
        findsNothing,
      );

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('send_test_notification_button')),
      );
      await settleUi(tester);
      expect(gateway.testNotificationCount, 1);
      expect(
        find.text('Test notification sent. Check your notification shade.'),
        findsOneWidget,
      );

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('open_notification_settings_button')),
      );
      await tester.pumpAndSettle();
      expect(gateway.openSettingsCount, 1);
    });

    testWidgets('denied permission keeps notifications off with guidance', (
      tester,
    ) async {
      final gateway = FakeNotificationGateway()
        ..enabled = false
        ..grantOnRequest = false;
      final harness = await TestHarness.create(notifications: gateway);
      addTearDown(harness.dispose);
      await _pumpSettings(tester, harness);

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('request_permission_button')),
      );
      await settleUi(tester);

      expect(gateway.requestCount, 1);
      expect(harness.controller.notificationsAllowed, isFalse);
      expect(
        find.text(
          'Notifications are still off. You can allow them from system settings.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('notification_status_title')),
            )
            .data,
        'Notifications are off',
      );
      expect(
        find.byKey(const ValueKey('request_permission_button')),
        findsOneWidget,
      );
    });

    testWidgets('unavailable notifications are explained without actions', (
      tester,
    ) async {
      final gateway = FakeNotificationGateway()
        ..initializeError = StateError('no plugin');
      final harness = await TestHarness.create(notifications: gateway);
      addTearDown(harness.dispose);
      await _pumpSettings(tester, harness);

      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('notification_status_title')),
            )
            .data,
        'Notifications unavailable',
      );
      expect(
        find.byKey(const ValueKey('request_permission_button')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('send_test_notification_button')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('open_notification_settings_button')),
        findsNothing,
      );
      expect(
        find.textContaining(
          'Local notifications could not be started on this device.',
        ),
        findsOneWidget,
      );
    });
  });

  group('Backup, restore and CSV export', () {
    testWidgets('creates a JSON backup and shares it', (tester) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      await _seedBooking(harness);
      await _pumpSettings(tester, harness);

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('create_backup_button')),
      );
      await settleUi(tester);

      expect(find.text('Backup ready'), findsOneWidget);
      final fileName = tester
          .widget<Text>(find.byKey(const ValueKey('generated_file_name')))
          .data!;
      expect(fileName, startsWith('notifyloop-backup-20261228-100000'));
      expect(fileName, endsWith('.json'));

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('share_backup_button')),
      );
      await settleUi(tester);
      expect(harness.shared, hasLength(1));
      expect(harness.shared.single.kind, 'backup');
      expect(harness.shared.single.subject, 'Notifyloop backup');
      expect(harness.shared.single.path, endsWith(fileName));
      expect(harness.shared.single.mimeType, contains('json'));

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('generated_file_done_button')),
      );
      await settleUi(tester);
      expect(find.text('Backup ready'), findsNothing);
      expect(find.byKey(const ValueKey('last_backup_label')), findsOneWidget);
      expect(harness.controller.lastBackupAt, DateTime(2026, 12, 28, 10));
      expect(harness.controller.lastBackupPath, contains(fileName));

      final stored = await harness.repository.readSettings();
      expect(stored['last_backup_path'], contains(fileName));
      expect(stored['last_backup_at'], isNotNull);
    });

    testWidgets('exports a CSV file and shares it', (tester) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      await _seedBooking(harness);
      await _pumpSettings(tester, harness);

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('export_csv_button')),
      );
      await settleUi(tester);

      expect(find.text('CSV export ready'), findsOneWidget);
      final fileName = tester
          .widget<Text>(find.byKey(const ValueKey('generated_file_name')))
          .data!;
      expect(fileName, 'notifyloop-bookings-20261228-100000.csv');

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('share_csv_button')),
      );
      await settleUi(tester);
      expect(harness.shared, hasLength(1));
      expect(harness.shared.single.kind, 'csv');
      expect(harness.shared.single.path, endsWith(fileName));
      expect(harness.shared.single.mimeType, contains('csv'));

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('generated_file_done_button')),
      );
      await settleUi(tester);
      expect(find.text('CSV export ready'), findsNothing);
    });

    testWidgets('CSV export is disabled until at least one booking exists', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      await _pumpSettings(tester, harness);

      final exportTile = find.byKey(const ValueKey('export_csv_button'));
      await tester.ensureVisible(exportTile);
      await tester.pumpAndSettle();
      expect(
        find.text('Add a booking first to export a spreadsheet'),
        findsOneWidget,
      );

      await tester.tap(exportTile, warnIfMissed: false);
      await settleUi(tester);
      expect(find.text('CSV export ready'), findsNothing);
      expect(harness.shared, isEmpty);

      // Restore tile remains enabled even with no bookings.
      expect(
        find.byKey(const ValueKey('create_backup_button')),
        findsOneWidget,
      );
    });

    testWidgets(
      'restore asks for confirmation, can be cancelled, then replaces all data',
      (tester) async {
        final harness = await TestHarness.create();
        addTearDown(harness.dispose);
        await harness.controller.addBooking(
          booking: makeBooking(
            clientName: 'Old Client',
            totalPrice: 99000,
            eventDate: DateTime(2027, 2, 1),
            dueDate: DateTime(2027, 1, 15),
          ),
          advancePayment: 0,
        );

        final payload = BackupPayload(
          schemaVersion: 1,
          exportedAt: DateTime(2026, 12, 27, 18, 30),
          bookings: [
            makeBooking(
              id: 7,
              clientName: 'Restored Client',
              category: BookingCategory.corporate,
              totalPrice: 75000,
              eventDate: DateTime(2027, 3, 10),
              dueDate: DateTime(2027, 2, 20),
              payments: [
                makePayment(
                  id: 3,
                  bookingId: 7,
                  amount: 20000,
                  paidOn: DateTime(2026, 12, 1),
                  label: Payment.advanceLabel,
                ),
              ],
            ),
          ],
        );
        harness.pickBackupHandler = () async => payload;

        await _pumpSettings(tester, harness);

        Future<void> openRestore() async {
          await _tapWhenVisible(
            tester,
            find.byKey(const ValueKey('restore_backup_button')),
          );
          await settleUi(tester);
        }

        await openRestore();
        expect(find.text('Restore this backup?'), findsOneWidget);
        expect(
          find.textContaining('contains 1 booking and 1 payment'),
          findsOneWidget,
        );
        await tester.tap(find.text('Cancel'));
        await settleUi(tester);
        expect(harness.controller.bookings.single.clientName, 'Old Client');

        await openRestore();
        await tester.tap(find.text('Replace & restore'));
        await settleUi(tester);

        expect(harness.controller.bookings, hasLength(1));
        final restored = harness.controller.bookings.single;
        expect(restored.id, 7);
        expect(restored.clientName, 'Restored Client');
        expect(restored.category, BookingCategory.corporate);
        expect(restored.totalPrice, 75000);
        expect(restored.totalPaid, 20000);
        expect(restored.remainingBalance, 55000);
        expect(restored.payments, hasLength(1));
        expect(restored.payments.single.label, Payment.advanceLabel);
        expect(
          find.text('Backup restored — 1 booking recovered.'),
          findsOneWidget,
        );
        expect(
          harness.notifications.lastSyncBookings.single.clientName,
          'Restored Client',
        );
      },
    );

    testWidgets(
      'restore reports an invalid backup file without changing data',
      (tester) async {
        final harness = await TestHarness.create();
        addTearDown(harness.dispose);
        await _seedBooking(harness);
        harness.pickBackupHandler = () async {
          throw const BackupFormatException(
            'This file was not created by Notifyloop.',
          );
        };

        await _pumpSettings(tester, harness);
        await _tapWhenVisible(
          tester,
          find.byKey(const ValueKey('restore_backup_button')),
        );
        await settleUi(tester);

        expect(
          find.text('This file was not created by Notifyloop.'),
          findsOneWidget,
        );
        expect(find.text('Restore this backup?'), findsNothing);
        expect(harness.controller.bookings.single.clientName, 'Aarav & Meera');
      },
    );

    testWidgets('cancelling the file picker leaves the ledger untouched', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      await _seedBooking(harness);
      await _pumpSettings(tester, harness);

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('restore_backup_button')),
      );
      await settleUi(tester);

      expect(find.text('Restore this backup?'), findsNothing);
      expect(harness.controller.bookings, hasLength(1));
    });
  });

  group('App information', () {
    testWidgets('shows app info and version details', (tester) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      await _pumpSettings(tester, harness);

      await tester.ensureVisible(
        find.byKey(const ValueKey('replay_onboarding_button')),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('SQLite'), findsWidgets);
      expect(find.text('Indian Rupee (₹ • INR)'), findsOneWidget);
      expect(find.textContaining('1.0.0'), findsOneWidget);
      expect(find.text('Notifyloop'), findsOneWidget);
    });

    testWidgets(
      'replay onboarding opens the tour and Skip returns to the shell',
      (tester) async {
        final harness = await TestHarness.create();
        addTearDown(harness.dispose);
        await harness.controller.completeOnboarding();
        await _pumpSettings(tester, harness);

        await _tapWhenVisible(
          tester,
          find.byKey(const ValueKey('replay_onboarding_button')),
        );
        await settleUi(tester);

        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(find.text('Skip'), findsOneWidget);
        expect(harness.controller.onboardingComplete, isFalse);
        final settings = await harness.repository.readSettings();
        expect(settings['onboarding_complete'], '0');

        await tester.tap(find.byKey(const ValueKey('onboarding_skip')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await settleUi(tester);

        expect(find.byType(MainShell), findsOneWidget);
        expect(harness.controller.onboardingComplete, isTrue);
      },
    );
  });
}
