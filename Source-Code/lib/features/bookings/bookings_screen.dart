import 'package:material_ui/material_ui.dart';

import '../../core/navigation/app_page_route.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_x.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/page_heading.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/models/booking.dart';
import '../../data/models/booking_category.dart';
import '../../data/models/payment_status.dart';
import '../../state/app_scope.dart';
import 'booking_form_screen.dart';
import 'widgets/booking_card.dart';

/// Bookings library with live search, category shortcuts and a detailed
/// status / category / event-date filter sheet.
class BookingsScreen extends StatefulWidget {
  const BookingsScreen({
    super.key,
    required this.onAddBooking,
    required this.onOpenBooking,
  });

  final VoidCallback onAddBooking;
  final ValueChanged<int> onOpenBooking;

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  final TextEditingController _searchController = TextEditingController();
  BookingFilter _filter = const BookingFilter();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearAll() {
    FocusManager.instance.primaryFocus?.unfocus();
    _searchController.clear();
    setState(() => _filter = const BookingFilter());
  }

  void _clearQueryOnly() {
    _searchController.clear();
    setState(() {});
  }

  Future<void> _openFilterSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showModalBottomSheet<BookingFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => _BookingFilterSheet(
        initial: _filter.copyWith(query: _searchController.text),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _filter = result);
  }

  Future<void> _openEdit(Booking booking) async {
    final result = await Navigator.of(context).push<BookingFormResult>(
      appPageRoute(BookingFormScreen(booking: booking)),
    );
    if (!mounted || result == null) return;
    showAppSnackBar(context, 'Booking updated.');
  }

  Future<void> _openDelete(Booking booking) async {
    final payments = booking.payments.length;
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: 'Delete this booking?',
      message:
          '${booking.clientName} • ${AppFormatters.shortDate(booking.eventDate)}\n\n'
          'This permanently removes the booking and its $payments recorded '
          '${payments == 1 ? 'payment' : 'payments'}. This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;
    final controller = AppScope.of(context, listen: false);
    try {
      await controller.deleteBooking(booking.id!);
      if (!mounted) return;
      showAppSnackBar(context, 'Booking deleted.');
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        "We couldn't delete this booking. Please try again.",
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final theme = Theme.of(context);
    final filter = _filter.copyWith(query: _searchController.text);
    final results = controller.filteredBookings(filter);
    final hasBookings = controller.totalBookings > 0;
    final activeCount = filter.activeFilterCount;

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontal = constraints.maxWidth >= 720 ? 32.0 : 20.0;
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(horizontal, 14, horizontal, 132),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FadeSlideIn(
                      child: PageHeading(
                        title: 'Bookings',
                        subtitle: hasBookings
                            ? '${controller.totalBookings} total • ${controller.openDeadlines.length} with a balance'
                            : 'Every client, event and balance in one place.',
                        trailing: _FilterButton(
                          activeCount: activeCount,
                          onPressed: _openFilterSheet,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    if (hasBookings) ...[
                      // Search bar.
                      TextField(
                        key: const ValueKey('bookings_search'),
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Search by client, event or phone',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchController.text.isEmpty
                              ? null
                              : IconButton(
                                  key: const ValueKey('bookings_search_clear'),
                                  tooltip: 'Clear search',
                                  onPressed: _clearQueryOnly,
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 20,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Quick category filters.
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        clipBehavior: Clip.none,
                        child: Row(
                          children: [
                            _QuickCategoryChip(
                              key: const ValueKey('category_chip_all'),
                              label: 'All',
                              icon: Icons.apps_rounded,
                              selected: filter.category == null,
                              onTap: () => setState(
                                () =>
                                    _filter = _filter.copyWith(category: null),
                              ),
                            ),
                            for (final category in BookingCategory.values) ...[
                              const SizedBox(width: 8),
                              _QuickCategoryChip(
                                key: ValueKey('category_chip_${category.name}'),
                                label: category.shortLabel,
                                icon: category.icon,
                                selected: filter.category == category,
                                accent: category.color,
                                softColor: category.softColor,
                                onTap: () => setState(
                                  () => _filter = _filter.copyWith(
                                    category: filter.category == category
                                        ? null
                                        : category,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      if (activeCount > 0 ||
                          filter.query.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (filter.status != null)
                              _ActiveFilterChip(
                                key: const ValueKey('active_status_filter'),
                                label: filter.status!.label,
                                icon: filter.status!.icon,
                                onRemove: () => setState(
                                  () =>
                                      _filter = _filter.copyWith(status: null),
                                ),
                              ),
                            if (filter.category != null)
                              _ActiveFilterChip(
                                key: const ValueKey('active_category_filter'),
                                label: filter.category!.label,
                                icon: filter.category!.icon,
                                onRemove: () => setState(
                                  () => _filter = _filter.copyWith(
                                    category: null,
                                  ),
                                ),
                              ),
                            if (filter.hasDateRange)
                              _ActiveFilterChip(
                                key: const ValueKey('active_date_filter'),
                                label: _dateRangeLabel(filter),
                                icon: Icons.date_range_rounded,
                                onRemove: () => setState(
                                  () => _filter = _filter.copyWith(
                                    eventFrom: null,
                                    eventTo: null,
                                  ),
                                ),
                              ),
                            TextButton(
                              key: const ValueKey('clear_all_filters'),
                              onPressed: _clearAll,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                'Clear all',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: AppColors.purple,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                    ],

                    if (!hasBookings)
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 80),
                        child: SurfaceCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                          child: EmptyState(
                            icon: Icons.event_note_rounded,
                            title: 'No bookings yet',
                            message:
                                'Create your first booking to track the client, event date, '
                                'payments and reminders — all in one place.',
                            actionLabel: 'Add your first booking',
                            onAction: widget.onAddBooking,
                          ),
                        ),
                      )
                    else if (results.isEmpty)
                      FadeSlideIn(
                        child: SurfaceCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                          child: EmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'No bookings match',
                            message:
                                'Try a different search or clear some filters to see all '
                                '${controller.totalBookings} ${controller.totalBookings == 1 ? 'booking' : 'bookings'}.',
                            actionLabel: 'Clear search & filters',
                            actionIcon: Icons.filter_alt_off_rounded,
                            onAction: _clearAll,
                            compact: true,
                          ),
                        ),
                      )
                    else ...[
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 10),
                        child: Text(
                          '${results.length} ${results.length == 1 ? 'booking' : 'bookings'}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: AppColors.inkMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      LayoutBuilder(
                        builder: (context, listConstraints) {
                          final columns = listConstraints.maxWidth >= 860
                              ? 2
                              : 1;
                          const spacing = 12.0;
                          final width =
                              (listConstraints.maxWidth -
                                  spacing * (columns - 1)) /
                              columns;
                          return Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: [
                              for (var i = 0; i < results.length; i++)
                                SizedBox(
                                  width: width,
                                  child: FadeSlideIn(
                                    key: ValueKey(
                                      'booking_item_${results[i].id}',
                                    ),
                                    delay: Duration(
                                      milliseconds: (i.clamp(0, 8) * 45),
                                    ),
                                    duration: const Duration(milliseconds: 380),
                                    child: BookingCard(
                                      key: ValueKey(
                                        'booking_card_${results[i].id}',
                                      ),
                                      booking: results[i],
                                      today: controller.today,
                                      onTap: () =>
                                          widget.onOpenBooking(results[i].id!),
                                      onEdit: () => _openEdit(results[i]),
                                      onDelete: () => _openDelete(results[i]),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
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

  static String _dateRangeLabel(BookingFilter filter) {
    final from = filter.eventFrom;
    final to = filter.eventTo;
    if (from != null && to != null) {
      return '${AppFormatters.dayMonth(from)} – ${AppFormatters.dayMonth(to)}';
    }
    if (from != null) return 'From ${AppFormatters.dayMonth(from)}';
    return 'Until ${AppFormatters.dayMonth(to!)}';
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.activeCount, required this.onPressed});

  final int activeCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Filter bookings',
      child: Semantics(
        button: true,
        label: activeCount > 0
            ? 'Filter bookings, $activeCount active'
            : 'Filter bookings',
        child: SurfaceCard(
          key: const ValueKey('bookings_filter_button'),
          padding: EdgeInsets.zero,
          borderRadius: 16,
          onTap: onPressed,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(Icons.tune_rounded, color: AppColors.navy, size: 22),
                if (activeCount > 0)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 17,
                        minHeight: 17,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: AppColors.purplePinkGradient,
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Text(
                        '$activeCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickCategoryChip extends StatelessWidget {
  const _QuickCategoryChip({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.accent = AppColors.purple,
    this.softColor = AppColors.purpleSoft,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final Color accent;
  final Color softColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? accent : AppColors.surface,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? accent : AppColors.border),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: selected ? Colors.white : accent),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected ? Colors.white : AppColors.navy,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveFilterChip extends StatelessWidget {
  const _ActiveFilterChip({
    super.key,
    required this.label,
    required this.icon,
    required this.onRemove,
  });

  final String label;
  final IconData icon;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 5, 4, 5),
      decoration: BoxDecoration(
        color: AppColors.purpleSoft,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.purple),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.purple,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 2),
          InkWell(
            onTap: onRemove,
            borderRadius: BorderRadius.circular(100),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Icon(
                Icons.close_rounded,
                size: 14,
                color: AppColors.purple.withValues(alpha: 0.8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BookingFilterSheet extends StatefulWidget {
  const _BookingFilterSheet({required this.initial});

  final BookingFilter initial;

  @override
  State<_BookingFilterSheet> createState() => _BookingFilterSheetState();
}

class _BookingFilterSheetState extends State<_BookingFilterSheet> {
  late PaymentStatus? _status;
  late BookingCategory? _category;
  late DateTime? _from;
  late DateTime? _to;

  @override
  void initState() {
    super.initState();
    _status = widget.initial.status;
    _category = widget.initial.category;
    _from = widget.initial.eventFrom;
    _to = widget.initial.eventTo;
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = AppScope.of(context, listen: false).today;
    final initial = (isFrom ? _from : _to) ?? _from ?? _to ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: isFrom ? 'Events from' : 'Events until',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _from = picked.dateOnly;
        if (_to != null && _to!.isBefore(_from!)) _to = _from;
      } else {
        _to = picked.dateOnly;
        if (_from != null && _from!.isAfter(_to!)) _from = _to;
      }
    });
  }

  void _reset() {
    setState(() {
      _status = null;
      _category = null;
      _from = null;
      _to = null;
    });
  }

  void _apply() {
    Navigator.of(context).pop(
      BookingFilter(
        query: widget.initial.query,
        category: _category,
        status: _status,
        eventFrom: _from,
        eventTo: _to,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = MediaQuery.sizeOf(context).height * 0.86;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height, maxWidth: 640),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Filter bookings',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Narrow down by payment status, category or event dates.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  key: const ValueKey('filter_reset_button'),
                  onPressed: _reset,
                  child: const Text('Reset'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SheetLabel('Payment status'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _FilterOptionChip(
                        key: const ValueKey('filter_status_any'),
                        label: 'Any status',
                        selected: _status == null,
                        onTap: () => setState(() => _status = null),
                      ),
                      for (final status in PaymentStatus.values)
                        _FilterOptionChip(
                          key: ValueKey('filter_status_${status.name}'),
                          label: status.label,
                          icon: status.icon,
                          selected: _status == status,
                          onTap: () => setState(
                            () => _status = _status == status ? null : status,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  _SheetLabel('Category'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _FilterOptionChip(
                        key: const ValueKey('filter_category_any'),
                        label: 'All categories',
                        selected: _category == null,
                        onTap: () => setState(() => _category = null),
                      ),
                      for (final category in BookingCategory.values)
                        _FilterOptionChip(
                          key: ValueKey('filter_category_${category.name}'),
                          label: category.label,
                          icon: category.icon,
                          selected: _category == category,
                          onTap: () => setState(
                            () => _category = _category == category
                                ? null
                                : category,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      _SheetLabel('Event date range'),
                      const Spacer(),
                      if (_from != null || _to != null)
                        TextButton(
                          key: const ValueKey('filter_date_clear'),
                          onPressed: () => setState(() {
                            _from = null;
                            _to = null;
                          }),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 30),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('Clear dates'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _DateRangeButton(
                          key: const ValueKey('filter_date_from'),
                          label: 'From',
                          value: _from == null
                              ? 'Any date'
                              : AppFormatters.shortDate(_from!),
                          active: _from != null,
                          onTap: () => _pickDate(isFrom: true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DateRangeButton(
                          key: const ValueKey('filter_date_to'),
                          label: 'Until',
                          value: _to == null
                              ? 'Any date'
                              : AppFormatters.shortDate(_to!),
                          active: _to != null,
                          onTap: () => _pickDate(isFrom: false),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: GradientButton(
                    key: const ValueKey('filter_apply_button'),
                    label: 'Apply filters',
                    icon: Icons.check_rounded,
                    height: 52,
                    onPressed: _apply,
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

class _SheetLabel extends StatelessWidget {
  const _SheetLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(fontWeight: FontWeight.w800, color: AppColors.navy),
    );
  }
}

class _FilterOptionChip extends StatelessWidget {
  const _FilterOptionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.purple : AppColors.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? AppColors.purple : AppColors.border,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 15,
                    color: selected ? Colors.white : AppColors.inkMuted,
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: selected ? Colors.white : AppColors.navy,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateRangeButton extends StatelessWidget {
  const _DateRangeButton({
    super.key,
    required this.label,
    required this.value,
    required this.active,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: active ? AppColors.purpleSoft : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: active ? AppColors.purple : AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_rounded,
                size: 17,
                color: active ? AppColors.purple : AppColors.inkMuted,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.inkMuted,
                        fontWeight: FontWeight.w600,
                        fontSize: 10.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: active ? AppColors.purple : AppColors.navy,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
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
