import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/date_x.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/page_heading.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/models/booking.dart';
import '../../state/app_scope.dart';

const List<String> _weekdayLabels = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Monthly calendar with purple event markers and pink open-payment-deadline
/// markers, plus an agenda for the selected day.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.onOpenBooking});

  final ValueChanged<int> onOpenBooking;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime? _visibleMonth;
  DateTime? _selectedDate;

  void _shiftMonth(int delta, DateTime today) {
    final current = _visibleMonth ?? monthStart(today);
    final next = addMonths(current, delta);
    setState(() {
      _visibleMonth = next;
      final selected = _selectedDate ?? today;
      if (selected.year != next.year || selected.month != next.month) {
        _selectedDate = next;
      }
    });
  }

  void _goToToday(DateTime today) {
    setState(() {
      _visibleMonth = monthStart(today);
      _selectedDate = today;
    });
  }

  void _selectDay(DateTime date) {
    setState(() {
      _selectedDate = date.dateOnly;
      final visible = _visibleMonth;
      if (visible == null ||
          visible.year != date.year ||
          visible.month != date.month) {
        _visibleMonth = monthStart(date);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final today = controller.today;
    final visibleMonth = _visibleMonth ?? monthStart(today);
    final selectedDate = _selectedDate ?? today;
    final bookings = controller.bookings;

    final monthBookings = bookings
        .where(
          (b) =>
              b.eventDate.year == visibleMonth.year &&
              b.eventDate.month == visibleMonth.month,
        )
        .toList();
    final monthDeadlines = bookings
        .where(
          (b) =>
              b.dueDate.year == visibleMonth.year &&
              b.dueDate.month == visibleMonth.month &&
              !b.isFullyPaid,
        )
        .toList();

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontal = constraints.maxWidth >= 720 ? 32.0 : 20.0;
          final wide = constraints.maxWidth >= 940;
          final heading = FadeSlideIn(
            child: PageHeading(
              title: 'Calendar',
              subtitle: "Events and payment deadlines at a glance.",
            ),
          );
          final monthNav = _MonthNavigator(
            visibleMonth: visibleMonth,
            isCurrentMonth:
                visibleMonth.year == today.year &&
                visibleMonth.month == today.month,
            eventCount: monthBookings.length,
            deadlineCount: monthDeadlines.length,
            onPrevious: () => _shiftMonth(-1, today),
            onNext: () => _shiftMonth(1, today),
            onToday: () => _goToToday(today),
          );
          final grid = _MonthCard(
            visibleMonth: visibleMonth,
            selectedDate: selectedDate,
            today: today,
            bookings: bookings,
            onSelectDay: _selectDay,
          );
          final agenda = _Agenda(
            selectedDate: selectedDate,
            today: today,
            bookings: bookings,
            onOpenBooking: widget.onOpenBooking,
          );

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(horizontal, 14, horizontal, 132),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading,
                    const SizedBox(height: 16),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: Column(
                              children: [
                                monthNav,
                                const SizedBox(height: 12),
                                grid,
                                const SizedBox(height: 12),
                                const _Legend(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 5,
                            child: FadeSlideIn(
                              delay: const Duration(milliseconds: 80),
                              child: agenda,
                            ),
                          ),
                        ],
                      )
                    else ...[
                      monthNav,
                      const SizedBox(height: 12),
                      grid,
                      const SizedBox(height: 12),
                      const _Legend(),
                      const SizedBox(height: 22),
                      agenda,
                    ],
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

class _MonthNavigator extends StatelessWidget {
  const _MonthNavigator({
    required this.visibleMonth,
    required this.isCurrentMonth,
    required this.eventCount,
    required this.deadlineCount,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final DateTime visibleMonth;
  final bool isCurrentMonth;
  final int eventCount;
  final int deadlineCount;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = eventCount == 0 && deadlineCount == 0
        ? 'Nothing scheduled this month'
        : '$eventCount ${eventCount == 1 ? 'event' : 'events'} • '
              '$deadlineCount payment ${deadlineCount == 1 ? 'deadline' : 'deadlines'}';

    return Row(
      children: [
        _MonthArrowButton(
          key: const ValueKey('calendar_prev'),
          icon: Icons.chevron_left_rounded,
          tooltip: 'Previous month',
          onTap: onPrevious,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Text(
                  AppFormatters.monthYear(visibleMonth),
                  key: ValueKey(
                    'month_label_${visibleMonth.year}_${visibleMonth.month}',
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 18.5,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                summary,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.inkMuted,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          key: const ValueKey('calendar_today'),
          onPressed: onToday,
          style: TextButton.styleFrom(
            foregroundColor: isCurrentMonth
                ? AppColors.inkMuted
                : AppColors.purple,
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            'Today',
            style: theme.textTheme.labelMedium?.copyWith(
              color: isCurrentMonth ? AppColors.inkMuted : AppColors.purple,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        _MonthArrowButton(
          key: const ValueKey('calendar_next'),
          icon: Icons.chevron_right_rounded,
          tooltip: 'Next month',
          onTap: onNext,
        ),
      ],
    );
  }
}

class _MonthArrowButton extends StatelessWidget {
  const _MonthArrowButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surface,
        shape: CircleBorder(side: BorderSide(color: AppColors.border)),
        elevation: 0,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, color: AppColors.navy, size: 24),
          ),
        ),
      ),
    );
  }
}

class _MonthCard extends StatelessWidget {
  const _MonthCard({
    required this.visibleMonth,
    required this.selectedDate,
    required this.today,
    required this.bookings,
    required this.onSelectDay,
  });

  final DateTime visibleMonth;
  final DateTime selectedDate;
  final DateTime today;
  final List<Booking> bookings;
  final ValueChanged<DateTime> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = monthStart(visibleMonth);
    final lead = mondayFirstWeekday(first);
    final totalDays = daysInMonth(visibleMonth.year, visibleMonth.month);
    final cellCount = ((lead + totalDays + 6) ~/ 7) * 7;
    final rows = cellCount ~/ 7;

    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
      borderRadius: 26,
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: Text(
                      _weekdayLabels[i],
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: i >= 5 ? AppColors.pinkDeep : AppColors.inkMuted,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0.035, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: Column(
              key: ValueKey(
                'calendar_grid_${visibleMonth.year}_${visibleMonth.month}',
              ),
              children: [
                for (var row = 0; row < rows; row++)
                  SizedBox(
                    height: 52,
                    child: Row(
                      children: [
                        for (var col = 0; col < 7; col++)
                          Expanded(
                            child: _buildCell(
                              row * 7 + col,
                              lead,
                              totalDays,
                              today,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCell(int index, int lead, int totalDays, DateTime today) {
    final dayNumber = index - lead + 1;
    final date = DateTime(visibleMonth.year, visibleMonth.month, dayNumber);
    final inMonth = dayNumber >= 1 && dayNumber <= totalDays;
    final isSelected = date.isSameDate(selectedDate);
    final isToday = date.isSameDate(today);

    final hasEvent = bookings.any((b) => b.eventDate.isSameDate(date));
    final hasDeadline = bookings.any(
      (b) => b.dueDate.isSameDate(date) && !b.isFullyPaid,
    );

    return _DayCell(
      key: ValueKey('calendar_day_${date.year}_${date.month}_${date.day}'),
      date: date,
      inMonth: inMonth,
      isSelected: isSelected,
      isToday: isToday,
      isWeekend:
          date.weekday == DateTime.saturday || date.weekday == DateTime.sunday,
      hasEvent: hasEvent,
      hasDeadline: hasDeadline,
      onTap: () => onSelectDay(date),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    super.key,
    required this.date,
    required this.inMonth,
    required this.isSelected,
    required this.isToday,
    required this.isWeekend,
    required this.hasEvent,
    required this.hasDeadline,
    required this.onTap,
  });

  final DateTime date;
  final bool inMonth;
  final bool isSelected;
  final bool isToday;
  final bool isWeekend;
  final bool hasEvent;
  final bool hasDeadline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final numberColor = isSelected
        ? Colors.white
        : !inMonth
        ? AppColors.inkFaint.withValues(alpha: 0.55)
        : isToday
        ? AppColors.purple
        : isWeekend
        ? AppColors.pinkDeep
        : AppColors.navy;

    final semantics = StringBuffer(AppFormatters.fullDate(date));
    if (isToday) semantics.write(', today');
    if (hasEvent) semantics.write(', has event');
    if (hasDeadline) semantics.write(', payment deadline');

    return Semantics(
      button: true,
      selected: isSelected,
      label: semantics.toString(),
      child: Padding(
        padding: const EdgeInsets.all(2.5),
        child: Material(
          color: isSelected
              ? Colors.transparent
              : isToday
              ? AppColors.purpleSoft
              : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: isToday && !isSelected
                ? const BorderSide(color: AppColors.purple, width: 1.4)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                gradient: isSelected ? AppColors.purplePinkGradient : null,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${date.day}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: numberColor,
                      fontWeight: isSelected || isToday
                          ? FontWeight.w800
                          : FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: 6,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasEvent)
                          _Marker(
                            color: isSelected
                                ? Colors.white
                                : inMonth
                                ? AppColors.purple
                                : AppColors.lavender,
                          ),
                        if (hasEvent && hasDeadline) const SizedBox(width: 3),
                        if (hasDeadline)
                          _Marker(
                            color: isSelected
                                ? AppColors.pinkBright
                                : inMonth
                                ? AppColors.pinkDeep
                                : AppColors.pink.withValues(alpha: 0.45),
                          ),
                      ],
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

class _Marker extends StatelessWidget {
  const _Marker({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 5.5,
      height: 5.5,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget item(Widget marker, String label) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          marker,
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.inkMuted,
              fontWeight: FontWeight.w700,
              fontSize: 11.5,
            ),
          ),
        ],
      );
    }

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 16,
      runSpacing: 8,
      children: [
        item(const _Marker(color: AppColors.purple), 'Event day'),
        item(const _Marker(color: AppColors.pinkDeep), 'Payment deadline'),
        item(
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: AppColors.purpleSoft,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: AppColors.purple, width: 1.3),
            ),
          ),
          'Today',
        ),
      ],
    );
  }
}

class _Agenda extends StatelessWidget {
  const _Agenda({
    required this.selectedDate,
    required this.today,
    required this.bookings,
    required this.onOpenBooking,
  });

  final DateTime selectedDate;
  final DateTime today;
  final List<Booking> bookings;
  final ValueChanged<int> onOpenBooking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final events =
        bookings.where((b) => b.eventDate.isSameDate(selectedDate)).toList()
          ..sort(
            (a, b) => a.clientName.toLowerCase().compareTo(
              b.clientName.toLowerCase(),
            ),
          );
    final deadlines =
        bookings
            .where((b) => b.dueDate.isSameDate(selectedDate) && !b.isFullyPaid)
            .toList()
          ..sort(
            (a, b) => a.clientName.toLowerCase().compareTo(
              b.clientName.toLowerCase(),
            ),
          );
    final isToday = selectedDate.isSameDate(today);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 46,
              height: 50,
              decoration: BoxDecoration(
                gradient: isToday ? AppColors.purplePinkGradient : null,
                color: isToday ? null : AppColors.surface,
                borderRadius: BorderRadius.circular(15),
                border: isToday ? null : Border.all(color: AppColors.border),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    AppFormatters.monthShort(selectedDate).toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isToday
                          ? Colors.white.withValues(alpha: 0.86)
                          : AppColors.pinkDeep,
                      fontWeight: FontWeight.w800,
                      fontSize: 9.5,
                      letterSpacing: 0.7,
                    ),
                  ),
                  Text(
                    '${selectedDate.day}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: isToday ? Colors.white : AppColors.navy,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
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
                    isToday
                        ? 'Today'
                        : AppFormatters.weekdayDateYear(selectedDate),
                    key: const ValueKey('calendar_agenda_title'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AppFormatters.fullDate(selectedDate),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.inkMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (events.isEmpty && deadlines.isEmpty)
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            borderRadius: 22,
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.purpleSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.event_available_rounded,
                    color: AppColors.purple,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nothing scheduled',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'No events or payment deadlines fall on this day. Tap a highlighted date to see its plans.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.inkMuted,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else ...[
          if (events.isNotEmpty) ...[
            _AgendaLabel(
              icon: Icons.event_rounded,
              color: AppColors.purple,
              label: 'Events • ${events.length}',
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < events.length; i++) ...[
              _AgendaTile(
                key: ValueKey('agenda_event_${events[i].id}'),
                booking: events[i],
                today: today,
                kind: _AgendaKind.event,
                onTap: () => onOpenBooking(events[i].id!),
              ),
              if (i < events.length - 1) const SizedBox(height: 8),
            ],
            if (deadlines.isNotEmpty) const SizedBox(height: 16),
          ],
          if (deadlines.isNotEmpty) ...[
            _AgendaLabel(
              icon: Icons.alarm_rounded,
              color: AppColors.pinkDeep,
              label: 'Payment deadlines • ${deadlines.length}',
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < deadlines.length; i++) ...[
              _AgendaTile(
                key: ValueKey('agenda_deadline_${deadlines[i].id}'),
                booking: deadlines[i],
                today: today,
                kind: _AgendaKind.deadline,
                onTap: () => onOpenBooking(deadlines[i].id!),
              ),
              if (i < deadlines.length - 1) const SizedBox(height: 8),
            ],
          ],
        ],
      ],
    );
  }
}

enum _AgendaKind { event, deadline }

class _AgendaLabel extends StatelessWidget {
  const _AgendaLabel({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: AppColors.navy,
            fontWeight: FontWeight.w800,
            fontSize: 12.5,
          ),
        ),
      ],
    );
  }
}

class _AgendaTile extends StatelessWidget {
  const _AgendaTile({
    super.key,
    required this.booking,
    required this.today,
    required this.kind,
    required this.onTap,
  });

  final Booking booking;
  final DateTime today;
  final _AgendaKind kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = booking.statusOn(today);
    final isDeadline = kind == _AgendaKind.deadline;

    return SurfaceCard(
      padding: const EdgeInsets.all(13),
      borderRadius: 20,
      onTap: onTap,
      child: Row(
        children: [
          CategoryAvatar(category: booking.category, size: 44),
          const SizedBox(width: 11),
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
                    fontSize: 14,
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
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(status: status, compact: true),
                    InfoPill(
                      label: isDeadline
                          ? '${AppFormatters.currency(booking.remainingBalance)} due'
                          : 'Event ${AppFormatters.relativeDay(booking.eventDate, today).toLowerCase()}',
                      icon: isDeadline
                          ? Icons.account_balance_wallet_rounded
                          : Icons.schedule_rounded,
                      background: isDeadline
                          ? AppColors.pinkSoft
                          : AppColors.purpleSoft,
                      foreground: isDeadline
                          ? AppColors.pinkDeep
                          : AppColors.purple,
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
