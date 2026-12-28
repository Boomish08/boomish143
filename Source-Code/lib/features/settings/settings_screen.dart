import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/navigation/app_page_route.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/page_heading.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/models/reminder_preferences.dart';
import '../../services/backup_service.dart';
import '../../services/file_share.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../onboarding/onboarding_screen.dart';

const String kAppVersion = '1.0.0';
const String kAppBuild = '1';

/// Reminder preferences, Android notification permission controls, local
/// backup / restore, CSV export and app information.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  bool _creatingBackup = false;
  bool _exportingCsv = false;
  bool _restoring = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(
        AppScope.of(context, listen: false).refreshNotificationState(),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Reminders
  // ---------------------------------------------------------------------------

  Future<void> _updateReminders(
    ReminderPreferences next, {
    bool askPermission = false,
  }) async {
    final controller = AppScope.of(context, listen: false);
    try {
      await controller.updateReminders(next);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        "We couldn't save your reminder preferences. Please try again.",
        isError: true,
      );
      return;
    }
    if (!mounted) return;

    if (askPermission && next.enabled) {
      if (!controller.notificationsReady) {
        showAppSnackBar(
          context,
          'Reminders saved, but notifications are unavailable on this device.',
          isError: true,
        );
      } else if (!controller.notificationsAllowed) {
        final granted = await controller.requestNotificationPermission();
        if (!mounted) return;
        showAppSnackBar(
          context,
          granted
              ? 'Reminders are on. You will be notified before events and deadlines.'
              : 'Reminders saved. Allow notifications so they can be delivered.',
          isError: !granted,
        );
      }
    } else if (askPermission && !next.enabled) {
      showAppSnackBar(
        context,
        'Reminders paused. Your bookings are unchanged.',
      );
    }
  }

  Future<void> _enableNotifications() async {
    final controller = AppScope.of(context, listen: false);
    final granted = await controller.requestNotificationPermission();
    if (!mounted) return;
    showAppSnackBar(
      context,
      granted ? 'Notifications are on. Reminders are scheduled.' : 'Notifications are still off. You can allow them from system settings.',
      isError: !granted,
    );
  }

  Future<void> _sendTestNotification() async {
    final controller = AppScope.of(context, listen: false);
    try {
      await controller.sendTestNotification();
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Test notification sent. Check your notification shade.',
      );
    } on StateError catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        "We couldn't send a test notification.",
        isError: true,
      );
    }
  }

  Future<void> _openSystemSettings() async {
    final controller = AppScope.of(context, listen: false);
    await controller.openNotificationSettings();
    if (!mounted) return;
    if (controller.notificationError != null) {
      showAppSnackBar(context, controller.notificationError!, isError: true);
    }
  }

  // ---------------------------------------------------------------------------
  // Backup, restore, CSV
  // ---------------------------------------------------------------------------

  Future<void> _createBackup() async {
    if (_creatingBackup) return;
    final controller = AppScope.of(context, listen: false);
    setState(() => _creatingBackup = true);
    try {
      final file = await controller.createLocalBackup();
      if (!mounted) return;
      setState(() => _creatingBackup = false);
      await _showGeneratedFileSheet(
        title: 'Backup ready',
        subtitle: 'A complete copy of your bookings and payments.',
        file: file,
        icon: Icons.cloud_done_rounded,
        onShare: () => controller.shareBackup(file),
        shareKey: const ValueKey('share_backup_button'),
        shareLabel: 'Share backup',
        bullets: const [
          'Includes every booking, advance and additional payment.',
          'Restore it from Settings on this or another device.',
          'Keep the file somewhere safe — it is never uploaded by Notifyloop.',
        ],
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _creatingBackup = false);
      showAppSnackBar(
        context,
        "We couldn't create a backup. Please try again.",
        isError: true,
      );
    }
  }

  Future<void> _restoreBackup() async {
    if (_restoring) return;
    final controller = AppScope.of(context, listen: false);
    final BackupPayload? payload;
    try {
      payload = await controller.pickBackupFile();
    } on BackupFormatException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, isError: true);
      return;
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        "We couldn't read that backup file.",
        isError: true,
      );
      return;
    }
    if (payload == null || !mounted) return;

    final bookingCount = payload.bookingCount;
    final paymentCount = payload.paymentCount;
    final when =
        '${AppFormatters.weekdayDateYear(payload.exportedAt)} at '
        '${AppFormatters.time(payload.exportedAt)}';
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: 'Restore this backup?',
      message:
          'Backup from $when contains $bookingCount '
          '${bookingCount == 1 ? 'booking' : 'bookings'} and $paymentCount '
          '${paymentCount == 1 ? 'payment' : 'payments'}.\n\n'
          'Restoring replaces ALL bookings and payments currently on this device. '
          'Your reminder preferences stay as they are. This cannot be undone.',
      confirmLabel: 'Replace & restore',
      destructive: true,
      icon: Icons.settings_backup_restore_rounded,
    );
    if (!confirmed || !mounted) return;

    setState(() => _restoring = true);
    try {
      await controller.restoreBackup(payload);
      if (!mounted) return;
      setState(() => _restoring = false);
      showAppSnackBar(
        context,
        'Backup restored — $bookingCount ${bookingCount == 1 ? 'booking' : 'bookings'} recovered.',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _restoring = false);
      showAppSnackBar(
        context,
        "We couldn't restore that backup, so your current data is unchanged.",
        isError: true,
      );
    }
  }

  Future<void> _exportCsv() async {
    if (_exportingCsv) return;
    final controller = AppScope.of(context, listen: false);
    if (controller.totalBookings == 0) {
      showAppSnackBar(
        context,
        'Add a booking first, then export it as a CSV file.',
        isError: true,
      );
      return;
    }
    setState(() => _exportingCsv = true);
    try {
      final file = await controller.exportCsv();
      if (!mounted) return;
      setState(() => _exportingCsv = false);
      await _showGeneratedFileSheet(
        title: 'CSV export ready',
        subtitle: 'A spreadsheet-friendly summary of every booking.',
        file: file,
        icon: Icons.table_chart_rounded,
        onShare: () => controller.shareCsv(file),
        shareKey: const ValueKey('share_csv_button'),
        shareLabel: 'Share CSV',
        bullets: const [
          'Opens in Excel, Google Sheets or Numbers.',
          'Includes totals, balances, statuses and payment history.',
          'Amounts are in INR (₹) with ISO dates for easy sorting.',
        ],
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _exportingCsv = false);
      showAppSnackBar(
        context,
        "We couldn't export your bookings. Please try again.",
        isError: true,
      );
    }
  }

  Future<void> _showGeneratedFileSheet({
    required String title,
    required String subtitle,
    required GeneratedFile file,
    required IconData icon,
    required Future<void> Function() onShare,
    required Key shareKey,
    required String shareLabel,
    required List<String> bullets,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _GeneratedFileSheet(
        title: title,
        subtitle: subtitle,
        file: file,
        icon: icon,
        onShare: onShare,
        shareKey: shareKey,
        shareLabel: shareLabel,
        bullets: bullets,
      ),
    );
  }

  Future<void> _replayOnboarding() async {
    final controller = AppScope.of(context, listen: false);
    try {
      await controller.reopenOnboarding();
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        "We couldn't open the tour right now.",
        isError: true,
      );
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      appPageRoute(const OnboardingScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final reminders = controller.reminders;

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontal = constraints.maxWidth >= 720 ? 32.0 : 20.0;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(horizontal, 14, horizontal, 132),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FadeSlideIn(
                      child: PageHeading(
                        title: 'Settings',
                        subtitle: 'Reminders, backups and app information.',
                      ),
                    ),
                    const SizedBox(height: 18),

                    // ---------------------------------------------------------
                    // Reminders
                    // ---------------------------------------------------------
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 50),
                      child: SurfaceCard(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _CardHeader(
                              icon: Icons.notifications_active_rounded,
                              iconColor: AppColors.purple,
                              iconBackground: AppColors.purpleSoft,
                              title: 'Reminders',
                              subtitle: reminders.leadSummary,
                            ),
                            const SizedBox(height: 12),
                            _ToggleTile(
                              icon: Icons.notifications_rounded,
                              iconColor: AppColors.purple,
                              iconBackground: AppColors.purpleSoft,
                              title: 'Booking reminders',
                              subtitle:
                                  'Master switch for all local notifications',
                              value: reminders.enabled,
                              switchKey: const ValueKey(
                                'reminder_master_switch',
                              ),
                              onChanged: (value) => _updateReminders(
                                reminders.copyWith(enabled: value),
                                askPermission: true,
                              ),
                            ),
                            const Divider(height: 22),
                            _ToggleTile(
                              icon: Icons.event_available_rounded,
                              iconColor: AppColors.purple,
                              iconBackground: AppColors.purpleSoft,
                              title: 'Event reminders',
                              subtitle: 'Before each upcoming event',
                              value: reminders.eventReminders,
                              switchKey: const ValueKey(
                                'event_reminder_switch',
                              ),
                              onChanged: reminders.enabled
                                  ? (value) => _updateReminders(
                                      reminders.copyWith(eventReminders: value),
                                    )
                                  : null,
                            ),
                            _ChoiceRow(
                              label: 'Notify me',
                              enabled:
                                  reminders.enabled && reminders.eventReminders,
                              children: [
                                for (final days
                                    in ReminderPreferences.leadOptions)
                                  _OptionPill(
                                    key: ValueKey('event_lead_$days'),
                                    label: ReminderPreferences.leadLabel(days),
                                    selected: reminders.eventLeadDays == days,
                                    enabled:
                                        reminders.enabled &&
                                        reminders.eventReminders,
                                    onTap: () => _updateReminders(
                                      reminders.copyWith(eventLeadDays: days),
                                    ),
                                  ),
                              ],
                            ),
                            const Divider(height: 22),
                            _ToggleTile(
                              icon: Icons.alarm_rounded,
                              iconColor: AppColors.pinkDeep,
                              iconBackground: AppColors.pinkSoft,
                              title: 'Payment reminders',
                              subtitle: 'While a balance is still open',
                              value: reminders.paymentReminders,
                              switchKey: const ValueKey(
                                'payment_reminder_switch',
                              ),
                              onChanged: reminders.enabled
                                  ? (value) => _updateReminders(
                                      reminders.copyWith(
                                        paymentReminders: value,
                                      ),
                                    )
                                  : null,
                            ),
                            _ChoiceRow(
                              label: 'Notify me',
                              enabled:
                                  reminders.enabled &&
                                  reminders.paymentReminders,
                              children: [
                                for (final days
                                    in ReminderPreferences.leadOptions)
                                  _OptionPill(
                                    key: ValueKey('payment_lead_$days'),
                                    label: ReminderPreferences.leadLabel(days),
                                    selected: reminders.paymentLeadDays == days,
                                    enabled:
                                        reminders.enabled &&
                                        reminders.paymentReminders,
                                    onTap: () => _updateReminders(
                                      reminders.copyWith(paymentLeadDays: days),
                                    ),
                                  ),
                              ],
                            ),
                            const Divider(height: 22),
                            Text(
                              'Reminder time',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                  ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Reminders arrive at this local time on the chosen day.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.inkMuted,
                                    fontSize: 11.8,
                                  ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final hour
                                    in ReminderPreferences.hourOptions)
                                  _OptionPill(
                                    key: ValueKey('reminder_hour_$hour'),
                                    label: ReminderPreferences.hourLabel(hour),
                                    icon: hour >= 18
                                        ? Icons.bedtime_outlined
                                        : Icons.wb_sunny_outlined,
                                    selected: reminders.reminderHour == hour,
                                    enabled: reminders.enabled,
                                    onTap: () => _updateReminders(
                                      reminders.copyWith(reminderHour: hour),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _InfoNote(
                              icon: Icons.lightbulb_outline_rounded,
                              color: AppColors.purple,
                              background: AppColors.purpleSoft,
                              text:
                                  'Reminders are scheduled on this device. If the preferred time '
                                  'has already passed for an event or deadline that is still ahead, '
                                  'Notifyloop nudges you about 5 minutes after opening.',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ---------------------------------------------------------
                    // Notification status
                    // ---------------------------------------------------------
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 80),
                      child: _NotificationCard(
                        controller: controller,
                        onEnable: _enableNotifications,
                        onSendTest: _sendTestNotification,
                        onOpenSettings: _openSystemSettings,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ---------------------------------------------------------
                    // Backup & export
                    // ---------------------------------------------------------
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 110),
                      child: SurfaceCard(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _CardHeader(
                              icon: Icons.backup_outlined,
                              iconColor: Color(0xFF2563EB),
                              iconBackground: Color(0xFFE8F0FF),
                              title: 'Backup & export',
                              subtitle: 'Keep a safe copy of your ledger, or take it with you.',
                            ),
                            const SizedBox(height: 10),
                            _ActionTile(
                              key: const ValueKey('create_backup_button'),
                              icon: Icons.cloud_upload_outlined,
                              iconColor: AppColors.purple,
                              iconBackground: AppColors.purpleSoft,
                              title: 'Create local backup',
                              subtitle: 'Save all bookings and payments as a JSON file',
                              loading: _creatingBackup,
                              onTap: _creatingBackup ? null : _createBackup,
                            ),
                            if (controller.lastBackupAt != null) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  2,
                                  10,
                                  8,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      size: 14,
                                      color: AppColors.success,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Last backup: ${AppFormatters.shortDate(controller.lastBackupAt!)} '
                                        'at ${AppFormatters.time(controller.lastBackupAt!)}'
                                        '${controller.lastBackupPath == null ? '' : ' • ${p.basename(controller.lastBackupPath!)}'}',
                                        key: const ValueKey(
                                          'last_backup_label',
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: AppColors.inkMuted,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 11,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const Divider(height: 6),
                            _ActionTile(
                              key: const ValueKey('restore_backup_button'),
                              icon: Icons.settings_backup_restore_rounded,
                              iconColor: AppColors.pinkDeep,
                              iconBackground: AppColors.pinkSoft,
                              title: 'Restore from backup',
                              subtitle: 'Pick a Notifyloop JSON backup to replace current data',
                              loading: _restoring,
                              onTap: _restoring ? null : _restoreBackup,
                            ),
                            const Divider(height: 6),
                            _ActionTile(
                              key: const ValueKey('export_csv_button'),
                              icon: Icons.table_view_rounded,
                              iconColor: AppColors.success,
                              iconBackground: AppColors.successSoft,
                              title: 'Export bookings as CSV',
                              subtitle: controller.totalBookings == 0
                                  ? 'Add a booking first to export a spreadsheet'
                                  : 'Spreadsheet with totals, balances, statuses and payments',
                              loading: _exportingCsv,
                              onTap:
                                  (_exportingCsv ||
                                      controller.totalBookings == 0)
                                  ? null
                                  : _exportCsv,
                            ),
                            const SizedBox(height: 12),
                            const _InfoNote(
                              icon: Icons.lock_outline_rounded,
                              color: AppColors.success,
                              background: AppColors.successSoft,
                              text:
                                  'Files are stored privately in this app and never uploaded. '
                                  'Use Share to send a backup to Drive, email or another app.',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ---------------------------------------------------------
                    // App information
                    // ---------------------------------------------------------
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 140),
                      child: SurfaceCard(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const AppLogo(size: 56),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: AppWordmark(
                                    fontSize: 25,
                                    subtitle:
                                        'Bookings, payments & peace of mind.',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Notifyloop helps event professionals keep every booking, '
                              'payment and reminder in one calm, private workspace.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.inkMuted,
                                    height: 1.5,
                                    fontSize: 12.5,
                                  ),
                            ),
                            const SizedBox(height: 14),
                            const _InfoRow(
                              icon: Icons.storage_rounded,
                              label: 'Storage',
                              value: 'SQLite • on this device',
                            ),
                            const Divider(height: 1),
                            const _InfoRow(
                              icon: Icons.currency_rupee_rounded,
                              label: 'Currency',
                              value: 'Indian Rupee (₹ • INR)',
                            ),
                            const Divider(height: 1),
                            const _InfoRow(
                              icon: Icons.info_outline_rounded,
                              label: 'Version',
                              value: '$kAppVersion ($kAppBuild)',
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              width: double.infinity,
                              child: TextButton.icon(
                                key: const ValueKey('replay_onboarding_button'),
                                onPressed: _replayOnboarding,
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.purple,
                                  backgroundColor: AppColors.purpleSoft,
                                  minimumSize: const Size(0, 46),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.slideshow_rounded,
                                  size: 19,
                                ),
                                label: const Text(
                                  'Replay onboarding tour',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Center(
                              child: Text(
                                'No account needed • Works offline',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: AppColors.inkFaint,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 11,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Notification status card
// -----------------------------------------------------------------------------

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.controller,
    required this.onEnable,
    required this.onSendTest,
    required this.onOpenSettings,
  });

  final AppController controller;
  final VoidCallback onEnable;
  final VoidCallback onSendTest;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ready = controller.notificationsReady;
    final allowed = controller.notificationsAllowed;
    final error = controller.notificationError;
    final showSchedulingError = allowed && error != null;

    final Color accent;
    final Color soft;
    final IconData statusIcon;
    final String title;
    final String message;

    if (!ready) {
      accent = AppColors.warning;
      soft = AppColors.warningSoft;
      statusIcon = Icons.notifications_off_rounded;
      title = 'Notifications unavailable';
      message =
          'Local notifications could not be started on this device. '
          'Your bookings and reminders still work inside the app.';
    } else if (allowed) {
      accent = AppColors.success;
      soft = AppColors.successSoft;
      statusIcon = Icons.notifications_active_rounded;
      title = 'Notifications are on';
      message = 'Notifyloop can deliver event and payment reminders to your notification shade.';
    } else {
      accent = AppColors.danger;
      soft = AppColors.dangerSoft;
      statusIcon = Icons.notifications_off_rounded;
      title = 'Notifications are off';
      message =
          'Android is blocking Notifyloop notifications. Allow them so your '
          'scheduled reminders can be delivered.';
    }

    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardHeader(
            icon: Icons.mark_email_unread_outlined,
            iconColor: AppColors.pinkDeep,
            iconBackground: AppColors.pinkSoft,
            title: 'Notification status',
            subtitle: 'Permission and delivery on this device',
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: soft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(statusIcon, color: accent, size: 21),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        key: const ValueKey('notification_status_title'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: accent == AppColors.success
                              ? const Color(0xFF086347)
                              : accent == AppColors.danger
                              ? const Color(0xFF9F1F2E)
                              : const Color(0xFF8A5200),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        message,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: accent == AppColors.success
                              ? const Color(0xFF116B50)
                              : accent == AppColors.danger
                              ? const Color(0xFF9F1F2E)
                              : const Color(0xFF8A5200),
                          height: 1.4,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (showSchedulingError) ...[
            const SizedBox(height: 10),
            _InfoNote(
              icon: Icons.error_outline_rounded,
              color: AppColors.warning,
              background: AppColors.warningSoft,
              text: error,
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (ready && !allowed)
                FilledButton.icon(
                  key: const ValueKey('request_permission_button'),
                  onPressed: onEnable,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  icon: const Icon(
                    Icons.notifications_active_rounded,
                    size: 18,
                  ),
                  label: const Text('Enable notifications'),
                ),
              if (ready && allowed)
                OutlinedButton.icon(
                  key: const ValueKey('send_test_notification_button'),
                  onPressed: onSendTest,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  icon: const Icon(Icons.send_rounded, size: 17),
                  label: const Text('Send test notification'),
                ),
              if (ready)
                OutlinedButton.icon(
                  key: const ValueKey('open_notification_settings_button'),
                  onPressed: onOpenSettings,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: const Text('System settings'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Shared settings widgets
// -----------------------------------------------------------------------------

class _CardHeader extends StatelessWidget {
  const _CardHeader({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: iconBackground,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: iconColor, size: 21),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.inkMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ToggleTile extends StatelessWidget {
  const _ToggleTile({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.switchKey,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Key? switchKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onChanged != null;
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: enabled ? iconBackground : AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: enabled ? iconColor : AppColors.inkFaint,
            size: 20,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.8,
                  color: enabled ? AppColors.ink : AppColors.inkMuted,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.inkMuted,
                  fontSize: 11.6,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Switch(
          key: switchKey,
          value: value,
          onChanged: onChanged,
          activeTrackColor: AppColors.purple,
          activeThumbColor: Colors.white,
          inactiveTrackColor: AppColors.borderStrong,
          inactiveThumbColor: Colors.white,
          trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
      ],
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.label,
    required this.enabled,
    required this.children,
  });

  final String label;
  final bool enabled;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: enabled ? AppColors.inkMuted : AppColors.inkFaint,
              fontWeight: FontWeight.w700,
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: children),
        ],
      ),
    );
  }
}

class _OptionPill extends StatelessWidget {
  const _OptionPill({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = enabled && selected;
    final foreground = !enabled
        ? AppColors.inkFaint
        : active
        ? Colors.white
        : AppColors.navy;

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: active ? AppColors.purple : AppColors.surface,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: active
                ? AppColors.purple
                : enabled
                ? AppColors.borderStrong
                : AppColors.border,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: AppColors.purple.withValues(alpha: 0.24),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(100),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 15, color: foreground),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: foreground,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 12.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoNote extends StatelessWidget {
  const _InfoNote({
    required this.icon,
    required this.color,
    required this.background,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.navySoft,
                height: 1.42,
                fontSize: 11.8,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.loading = false,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onTap != null && !loading;
    return Opacity(
      opacity: onTap == null && !loading ? 0.5 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: iconColor, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.inkMuted,
                          fontSize: 11.8,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (loading)
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                else
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.inkFaint,
                    size: 22,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.inkMuted),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.inkMuted,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppColors.navy,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Generated file bottom sheet (backup / CSV)
// -----------------------------------------------------------------------------

class _GeneratedFileSheet extends StatefulWidget {
  const _GeneratedFileSheet({
    required this.title,
    required this.subtitle,
    required this.file,
    required this.icon,
    required this.onShare,
    required this.shareKey,
    required this.shareLabel,
    required this.bullets,
  });

  final String title;
  final String subtitle;
  final GeneratedFile file;
  final IconData icon;
  final Future<void> Function() onShare;
  final Key shareKey;
  final String shareLabel;
  final List<String> bullets;

  @override
  State<_GeneratedFileSheet> createState() => _GeneratedFileSheetState();
}

class _GeneratedFileSheetState extends State<_GeneratedFileSheet> {
  bool _sharing = false;

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      await widget.onShare();
      if (!mounted) return;
      setState(() => _sharing = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sharing = false);
      showAppSnackBar(
        context,
        "We couldn't open the share sheet. Please try again.",
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final file = widget.file;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          maxWidth: 640,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: AppColors.purplePinkGradient,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.purple.withValues(alpha: 0.28),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Icon(widget.icon, color: Colors.white, size: 25),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.description_outlined,
                        color: AppColors.purple,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            file.fileName,
                            key: const ValueKey('generated_file_name'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${file.formattedSize} • ${AppFormatters.shortDate(file.createdAt)} at ${AppFormatters.time(file.createdAt)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.inkMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              for (final bullet in widget.bullets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: AppColors.success,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          bullet,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.navySoft,
                            height: 1.42,
                            fontSize: 12.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('generated_file_done_button'),
                      onPressed: _sharing
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Done'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: GradientButton(
                      key: widget.shareKey,
                      label: widget.shareLabel,
                      icon: Icons.ios_share_rounded,
                      height: 52,
                      isLoading: _sharing,
                      onPressed: _sharing ? null : _share,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
