import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_x.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/page_heading.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/models/booking.dart';
import '../../data/models/booking_category.dart';
import '../../data/models/payment_status.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';

/// Home dashboard: money at a glance, upcoming events and payment deadlines.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.onOpenTab,
    required this.onAddBooking,
    required this.onOpenBooking,
  });

  final ValueChanged<int> onOpenTab;
  final VoidCallback onAddBooking;
  final ValueChanged<int> onOpenBooking;

  Future<void> _handleBell(
    BuildContext context,
    AppController controller,
  ) async {
    if (!controller.notificationsReady) {
      showAppSnackBar(
        context,
        'Notifications are unavailable on this device.',
        isError: true,
      );
      return;
    }
    if (!controller.notificationsAllowed) {
      final granted = await controller.requestNotificationPermission();
      if (!context.mounted) return;
      showAppSnackBar(
        context,
        granted
            ? 'Reminders are on. You will be notified before events and deadlines.'
            : 'Notifications are off. You can enable them from Settings.',
        isError: !granted,
      );
      return;
    }
    onOpenTab(3);
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final now = controller.now;
    final today = controller.today;
    final upcoming = controller.upcomingEvents;
    final deadlines = controller.openDeadlines;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: AppColors.purple,
        backgroundColor: Colors.white,
        onRefresh: () async {
          try {
            await controller.refresh();
          } catch (_) {
            if (context.mounted) {
              showAppSnackBar(
                context,
                "We couldn't refresh your bookings.",
                isError: true,
              );
            }
          }
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontal = constraints.maxWidth >= 720 ? 32.0 : 20.0;
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(horizontal, 14, horizontal, 132),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Greeting header.
                      FadeSlideIn(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const AppLogo(
                                        size: 34,
                                        showShadow: false,
                                      ),
                                      const SizedBox(width: 9),
                                      Text(
                                        'Notifyloop',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 15.5,
                                              letterSpacing: -0.2,
                                            ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    AppFormatters.greeting(now),
                                    style: theme.textTheme.headlineLarge
                                        ?.copyWith(fontSize: 27),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    "Here's what's happening with your bookings.",
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: AppColors.inkMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: _HeaderBellButton(
                                controller: controller,
                                onPressed: () =>
                                    _handleBell(context, controller),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Outstanding balance hero.
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 60),
                        child: _BalanceHero(
                          controller: controller,
                          onAddBooking: onAddBooking,
                          onOpenCalendar: () => onOpenTab(2),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Summary metrics.
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 120),
                        child: _SummaryGrid(
                          controller: controller,
                          upcoming: upcoming,
                          deadlines: deadlines,
                          onOpenBookings: () => onOpenTab(1),
                          onOpenCalendar: () => onOpenTab(2),
                        ),
                      ),
                      const SizedBox(height: 26),

                      if (controller.totalBookings == 0)
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 200),
                          child: SurfaceCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 8,
                            ),
                            child: EmptyState(
                              icon: Icons.event_available_rounded,
                              title: 'Your first booking starts here',
                              message:
                                  'Add a client, event date and payment details. Notifyloop '
                                  'will track the balance, flag deadlines and remind you on time.',
                              actionLabel: 'Create your first booking',
                              onAction: onAddBooking,
                            ),
                          ),
                        )
                      else ...[
                        // Upcoming events.
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 180),
                          child: SectionHeader(
                            title: 'Upcoming events',
                            subtitle: upcoming.isEmpty
                                ? null
                                : '${upcoming.length} ${upcoming.length == 1 ? 'event' : 'events'} on the horizon',
                            actionLabel: upcoming.isNotEmpty
                                ? 'View all'
                                : null,
                            onAction: () => onOpenTab(1),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (upcoming.isEmpty)
                          const _InlineEmpty(
                            icon: Icons.event_busy_rounded,
                            color: AppColors.purple,
                            softColor: AppColors.purpleSoft,
                            title: 'No upcoming events',
                            message: 'New events you add will show up here.',
                          )
                        else
                          _UpcomingEventsGrid(
                            events: upcoming.take(3).toList(),
                            today: today,
                            onOpenBooking: onOpenBooking,
                          ),
                        const SizedBox(height: 26),

                        // Payment deadlines.
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 240),
                          child: SectionHeader(
                            title: 'Payment deadlines',
                            subtitle: deadlines.isEmpty
                                ? null
                                : 'Closest deadlines first',
                            actionLabel: deadlines.isNotEmpty
                                ? 'View all'
                                : null,
                            onAction: () => onOpenTab(1),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (deadlines.isEmpty)
                          const _InlineEmpty(
                            icon: Icons.task_alt_rounded,
                            color: AppColors.success,
                            softColor: AppColors.successSoft,
                            title: 'No pending payments',
                            message: 'Every booking is paid in full. Beautifully done.',
                          )
                        else
                          Column(
                            children: [
                              for (
                                var i = 0;
                                i < deadlines.take(3).length;
                                i++
                              ) ...[
                                FadeSlideIn(
                                  delay: Duration(milliseconds: 280 + i * 60),
                                  child: _DeadlineTile(
                                    booking: deadlines[i],
                                    today: today,
                                    onTap: () =>
                                        onOpenBooking(deadlines[i].id!),
                                  ),
                                ),
                                if (i < deadlines.take(3).length - 1)
                                  const SizedBox(height: 10),
                              ],
                            ],
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HeaderBellButton extends StatelessWidget {
  const _HeaderBellButton({required this.controller, required this.onPressed});

  final AppController controller;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final needsAttention =
        controller.notificationsReady &&
        !controller.notificationsAllowed &&
        controller.reminders.enabled;
    return Tooltip(
      message: needsAttention ? 'Enable reminders' : 'Reminder settings',
      child: SurfaceCard(
        padding: EdgeInsets.zero,
        borderRadius: 16,
        onTap: onPressed,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                needsAttention
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                color: needsAttention ? AppColors.pinkDeep : AppColors.navy,
                size: 23,
              ),
              if (needsAttention)
                Positioned(
                  top: 11,
                  right: 12,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: AppColors.pink,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BalanceHero extends StatelessWidget {
  const _BalanceHero({
    required this.controller,
    required this.onAddBooking,
    required this.onOpenCalendar,
  });

  final AppController controller;
  final VoidCallback onAddBooking;
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outstanding = controller.totalOutstanding;
    final collected = controller.totalCollected;
    final total = controller.totalValue;
    final openCount = controller.openDeadlines.length;
    final hasBookings = controller.totalBookings > 0;

    final String message;
    if (!hasBookings) {
      message = 'Add your first booking to start tracking payments.';
    } else if (outstanding <= 0) {
      message = 'Every booking is fully settled. Lovely work.';
    } else if (controller.overdueCount > 0) {
      final n = controller.overdueCount;
      message =
          '$n ${n == 1 ? 'deadline has' : 'deadlines have'} passed. Follow up today.';
    } else {
      message =
          'Across $openCount open ${openCount == 1 ? 'booking' : 'bookings'}.';
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.purple.withValues(alpha: 0.28),
            blurRadius: 34,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: AppColors.heroGradient),
          child: Stack(
            children: [
              // Decorative glow and rings.
              Positioned(
                top: -80,
                right: -60,
                child: Container(
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                ),
              ),
              Positioned(
                top: -20,
                right: 30,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.10),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -85,
                left: -45,
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.pink.withValues(alpha: 0.36),
                        AppColors.pink.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.10),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.account_balance_wallet_rounded,
                                color: Colors.white,
                                size: 14,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'OUTSTANDING BALANCE',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.88),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 10,
                                  letterSpacing: 0.9,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        if (openCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.pinkBright,
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Text(
                              '$openCount open',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.navy,
                                fontWeight: FontWeight.w800,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        AppFormatters.currency(outstanding),
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: Colors.white,
                          fontSize: 38,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      message,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.76),
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(
                        begin: 0,
                        end: controller.collectionRate,
                      ),
                      duration: const Duration(milliseconds: 750),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, child) {
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(100),
                          child: LinearProgressIndicator(
                            value: value,
                            minHeight: 8,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.16,
                            ),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.pinkBright,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${AppFormatters.currency(collected)} collected',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.84),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'of ${AppFormatters.currency(total)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.64),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          key: const ValueKey('dashboard_add_booking'),
                          onPressed: onAddBooking,
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.navy,
                            minimumSize: const Size(0, 46),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            textStyle: theme.textTheme.labelLarge?.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 19),
                          label: const Text('Add booking'),
                        ),
                        OutlinedButton.icon(
                          onPressed: onOpenCalendar,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.08,
                            ),
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.24),
                            ),
                            minimumSize: const Size(0, 46),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            textStyle: theme.textTheme.labelLarge?.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          icon: const Icon(
                            Icons.calendar_month_rounded,
                            size: 18,
                          ),
                          label: const Text('Calendar'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({
    required this.controller,
    required this.upcoming,
    required this.deadlines,
    required this.onOpenBookings,
    required this.onOpenCalendar,
  });

  final AppController controller;
  final List<Booking> upcoming;
  final List<Booking> deadlines;
  final VoidCallback onOpenBookings;
  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 780 ? 4 : 2;
        const spacing = 12.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        final upcomingCaption = upcoming.isEmpty
            ? 'Nothing scheduled'
            : 'Next: ${AppFormatters.dayMonth(upcoming.first.eventDate)}';
        final outstandingCaption = deadlines.isEmpty
            ? 'Nothing pending'
            : controller.overdueCount > 0
            ? '${controller.overdueCount} overdue'
            : '${deadlines.length} open ${deadlines.length == 1 ? 'balance' : 'balances'}';

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            SizedBox(
              width: width,
              child: _StatCard(
                icon: Icons.event_note_rounded,
                accent: AppColors.purple,
                softColor: AppColors.purpleSoft,
                value: '${controller.totalBookings}',
                label: 'Total bookings',
                caption: upcoming.isEmpty && controller.totalBookings > 0
                    ? 'All caught up'
                    : upcoming.isEmpty
                    ? 'Start adding events'
                    : '${upcoming.length} upcoming',
                onTap: onOpenBookings,
              ),
            ),
            SizedBox(
              width: width,
              child: _StatCard(
                icon: Icons.event_available_rounded,
                accent: AppColors.pinkDeep,
                softColor: AppColors.pinkSoft,
                value: '${upcoming.length}',
                label: 'Upcoming events',
                caption: upcomingCaption,
                onTap: onOpenCalendar,
              ),
            ),
            SizedBox(
              width: width,
              child: _StatCard(
                icon: Icons.account_balance_wallet_rounded,
                accent: const Color(0xFF2563EB),
                softColor: const Color(0xFFE8F0FF),
                value: AppFormatters.currency(controller.totalOutstanding),
                label: 'Outstanding',
                caption: outstandingCaption,
                onTap: onOpenBookings,
              ),
            ),
            SizedBox(
              width: width,
              child: _StatCard(
                icon: Icons.savings_rounded,
                accent: AppColors.success,
                softColor: AppColors.successSoft,
                value: AppFormatters.currency(controller.totalCollected),
                label: 'Collected',
                caption:
                    '${(controller.collectionRate * 100).round()}% of total value',
                onTap: onOpenBookings,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.accent,
    required this.softColor,
    required this.value,
    required this.label,
    required this.caption,
    required this.onTap,
  });

  final IconData icon;
  final Color accent;
  final Color softColor;
  final String value;
  final String label;
  final String caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      borderRadius: 22,
      onTap: onTap,
      child: SizedBox(
        height: 122,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: softColor,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: accent, size: 20),
                ),
                const Spacer(),
                const Icon(
                  Icons.arrow_outward_rounded,
                  color: AppColors.inkFaint,
                  size: 16,
                ),
              ],
            ),
            const SizedBox(height: 14),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  height: 1.15,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.navy,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.inkFaint,
                fontWeight: FontWeight.w600,
                fontSize: 10.8,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpcomingEventsGrid extends StatelessWidget {
  const _UpcomingEventsGrid({
    required this.events,
    required this.today,
    required this.onOpenBooking,
  });

  final List<Booking> events;
  final DateTime today;
  final ValueChanged<int> onOpenBooking;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 860 ? 3 : 1;
        const spacing = 12.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (var i = 0; i < events.length; i++)
              SizedBox(
                width: width,
                child: FadeSlideIn(
                  delay: Duration(milliseconds: 220 + i * 60),
                  child: _EventTile(
                    booking: events[i],
                    today: today,
                    onTap: () => onOpenBooking(events[i].id!),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({
    required this.booking,
    required this.today,
    required this.onTap,
  });

  final Booking booking;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = booking.category;
    final relative = AppFormatters.relativeDay(booking.eventDate, today);
    final soon = daysBetween(today, booking.eventDate) <= 1;

    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      borderRadius: 22,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 52,
            height: 58,
            decoration: BoxDecoration(
              color: category.softColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  AppFormatters.monthShort(booking.eventDate).toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: category.color,
                    fontWeight: FontWeight.w800,
                    fontSize: 9.5,
                    letterSpacing: 0.8,
                  ),
                ),
                Text(
                  '${booking.eventDate.day}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: category.color,
                    fontWeight: FontWeight.w800,
                    fontSize: 21,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  booking.clientName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  booking.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.inkMuted,
                    fontSize: 11.8,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    InfoPill(
                      label: category.shortLabel,
                      background: category.softColor,
                      foreground: category.color,
                    ),
                    InfoPill(
                      label: relative,
                      icon: Icons.schedule_rounded,
                      background: soon
                          ? AppColors.pinkSoft
                          : AppColors.purpleSoft,
                      foreground: soon ? AppColors.pinkDeep : AppColors.purple,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.inkFaint,
            size: 22,
          ),
        ],
      ),
    );
  }
}

class _DeadlineTile extends StatelessWidget {
  const _DeadlineTile({
    required this.booking,
    required this.today,
    required this.onTap,
  });

  final Booking booking;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = booking.statusOn(today);
    final daysLeft = daysBetween(today, booking.dueDate);
    final Color pillBackground;
    final Color pillForeground;
    if (status == PaymentStatus.overdue) {
      pillBackground = AppColors.dangerSoft;
      pillForeground = AppColors.danger;
    } else if (daysLeft <= 1) {
      pillBackground = AppColors.warningSoft;
      pillForeground = AppColors.warning;
    } else {
      pillBackground = AppColors.surfaceMuted;
      pillForeground = AppColors.inkMuted;
    }

    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      borderRadius: 22,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CategoryAvatar(category: booking.category, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        booking.clientName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppFormatters.currency(booking.remainingBalance),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  booking.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.inkMuted,
                    fontSize: 11.8,
                  ),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    StatusBadge(status: status, compact: true),
                    InfoPill(
                      label:
                          '${AppFormatters.deadlineLabel(booking.dueDate, today)} • ${AppFormatters.dayMonth(booking.dueDate)}',
                      icon: Icons.event_rounded,
                      background: pillBackground,
                      foreground: pillForeground,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineEmpty extends StatelessWidget {
  const _InlineEmpty({
    required this.icon,
    required this.color,
    required this.softColor,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final Color softColor;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      borderRadius: 22,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: softColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color, size: 22),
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
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
