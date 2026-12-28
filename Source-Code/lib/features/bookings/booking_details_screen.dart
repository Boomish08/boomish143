import 'package:material_ui/material_ui.dart';

import '../../core/navigation/app_page_route.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_x.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_backdrop.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/page_heading.dart';
import '../../core/widgets/surface_card.dart';
import '../../data/models/booking.dart';
import '../../data/models/booking_category.dart';
import '../../data/models/payment.dart';
import '../../data/models/payment_status.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import 'booking_form_screen.dart';

/// Full details of one booking: money summary, event information, payment
/// history timeline, plus edit / delete and "record a payment" actions.
class BookingDetailsScreen extends StatefulWidget {
  const BookingDetailsScreen({super.key, required this.bookingId});

  final int bookingId;

  @override
  State<BookingDetailsScreen> createState() => _BookingDetailsScreenState();
}

class _BookingDetailsScreenState extends State<BookingDetailsScreen> {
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
          'This permanently removes ${booking.clientName} together with '
          '$payments recorded ${payments == 1 ? 'payment' : 'payments'}. '
          'This cannot be undone.',
      confirmLabel: 'Delete booking',
      destructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;

    final controller = AppScope.of(context, listen: false);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await controller.deleteBooking(booking.id!);
      if (!mounted) return;
      navigator.pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: AppColors.navy,
            content: const Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.pinkBright,
                  size: 20,
                ),
                SizedBox(width: 10),
                Expanded(child: Text('Booking deleted.')),
              ],
            ),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        "We couldn't delete this booking. Please try again.",
        isError: true,
      );
    }
  }

  Future<void> _recordPayment(Booking booking) async {
    if (booking.isFullyPaid) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RecordPaymentSheet(bookingId: booking.id!),
    );
    if (!mounted || saved != true) return;
    showAppSnackBar(context, 'Payment recorded. Balance updated.');
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final booking = controller.findBooking(widget.bookingId);

    if (booking == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: const Text('Booking details'),
        ),
        body: AppBackdrop(
          child: Center(
            child: EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Booking not found',
              message: 'This booking may have been deleted or restored from another backup.',
              actionLabel: 'Go back',
              actionIcon: Icons.arrow_back_rounded,
              onAction: () => Navigator.of(context).maybePop(),
              compact: true,
            ),
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final today = controller.today;
    final status = booking.statusOn(today);
    final payments = booking.paymentsNewestFirst;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey('details_back_button'),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Booking details'),
        actions: [
          IconButton(
            key: const ValueKey('details_edit_button'),
            tooltip: 'Edit booking',
            onPressed: () => _openEdit(booking),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            key: const ValueKey('details_delete_button'),
            tooltip: 'Delete booking',
            onPressed: () => _openDelete(booking),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppColors.danger,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: AppBackdrop(
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FadeSlideIn(
                      child: _HeroCard(booking: booking, today: today),
                    ),
                    const SizedBox(height: 16),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 60),
                      child: booking.isFullyPaid
                          ? const _SettledBanner()
                          : GradientButton(
                              key: const ValueKey('record_payment_button'),
                              label: 'Record a payment',
                              icon: Icons.add_card_rounded,
                              onPressed: () => _recordPayment(booking),
                            ),
                    ),
                    if (status == PaymentStatus.overdue) ...[
                      const SizedBox(height: 12),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 80),
                        child: _OverdueNote(booking: booking, today: today),
                      ),
                    ],
                    const SizedBox(height: 20),

                    // Payment breakdown.
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 100),
                      child: _BreakdownCard(booking: booking),
                    ),
                    const SizedBox(height: 16),

                    // Event information.
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 140),
                      child: _InformationCard(
                        booking: booking,
                        today: today,
                        status: status,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Payment history.
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 180),
                      child: SectionHeader(
                        title: 'Payment history',
                        subtitle: payments.isEmpty
                            ? 'No payments recorded yet'
                            : '${payments.length} ${payments.length == 1 ? 'payment' : 'payments'} • '
                                  '${AppFormatters.currency(booking.totalPaid)} received',
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (payments.isEmpty)
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 200),
                        child: SurfaceCard(
                          padding: const EdgeInsets.all(14),
                          borderRadius: 22,
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: AppColors.pinkSoft,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(
                                  Icons.receipt_long_rounded,
                                  color: AppColors.pinkDeep,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'No payments yet',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Record the first payment and it will appear here with its date.',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: AppColors.inkMuted),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      SurfaceCard(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                        child: Column(
                          children: [
                            for (var i = 0; i < payments.length; i++) ...[
                              _PaymentHistoryTile(
                                key: ValueKey(
                                  'payment_history_${payments[i].id}',
                                ),
                                payment: payments[i],
                                isLast: i == payments.length - 1,
                              ),
                            ],
                          ],
                        ),
                      ),
                    const SizedBox(height: 20),
                    Center(
                      child: Text(
                        'Booking #${booking.id} • added ${AppFormatters.shortDate(booking.createdAt)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.inkFaint,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.booking, required this.today});

  final Booking booking;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = booking.category;
    final status = booking.statusOn(today);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.purple.withValues(alpha: 0.26),
            blurRadius: 32,
            offset: const Offset(0, 15),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: AppColors.heroGradient),
          child: Stack(
            children: [
              Positioned(
                top: -70,
                right: -50,
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                ),
              ),
              Positioned(
                bottom: -80,
                left: -40,
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.pink.withValues(alpha: 0.34),
                        AppColors.pink.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(17),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Icon(
                            category.icon,
                            color: Colors.white,
                            size: 27,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                booking.clientName,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 22,
                                  letterSpacing: -0.4,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                booking.eventTitle?.trim().isNotEmpty == true
                                    ? booking.eventTitle!
                                    : category.tagline,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.74),
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: status.softColor,
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(status.icon, size: 13, color: status.color),
                              const SizedBox(width: 4),
                              Text(
                                status.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: status.color,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _HeroPill(
                          icon: Icons.sell_rounded,
                          label: category.label,
                        ),
                        _HeroPill(
                          icon: Icons.calendar_today_rounded,
                          label: AppFormatters.weekdayDateYear(
                            booking.eventDate,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      booking.isFullyPaid ? 'FULLY PAID' : 'REMAINING BALANCE',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.76),
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                        fontSize: 10.5,
                      ),
                    ),
                    const SizedBox(height: 5),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        booking.isFullyPaid
                            ? AppFormatters.currency(booking.totalPrice)
                            : AppFormatters.currency(booking.remainingBalance),
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(100),
                      child: LinearProgressIndicator(
                        value: booking.paidFraction,
                        minHeight: 8,
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          booking.isFullyPaid
                              ? const Color(0xFF7BF1C4)
                              : AppColors.pinkBright,
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${AppFormatters.currency(booking.totalPaid)} paid of '
                            '${AppFormatters.currency(booking.totalPrice)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.86),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${(booking.paidFraction * 100).round()}%',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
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

class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white.withValues(alpha: 0.9)),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettledBanner extends StatelessWidget {
  const _SettledBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('fully_paid_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.task_alt_rounded,
              color: AppColors.success,
              size: 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fully paid',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: const Color(0xFF086347),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  'This booking is settled in full. Nothing more to collect.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: const Color(0xFF116B50),
                    fontSize: 11.8,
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

class _OverdueNote extends StatelessWidget {
  const _OverdueNote({required this.booking, required this.today});

  final Booking booking;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.danger,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${AppFormatters.deadlineLabel(booking.dueDate, today)} — '
              '${AppFormatters.currency(booking.remainingBalance)} is still outstanding. '
              'Record a payment once received.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFF9F1F2E),
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.purpleSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: AppColors.purple,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Payment breakdown',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _AmountRow(
            label: 'Total price',
            value: AppFormatters.currency(booking.totalPrice),
          ),
          const Divider(height: 1),
          _AmountRow(
            label: 'Advance payment',
            value: AppFormatters.currency(booking.advancePaid),
            valueColor: AppColors.inkMuted,
          ),
          const Divider(height: 1),
          _AmountRow(
            label: 'Total received',
            value: AppFormatters.currency(booking.totalPaid),
            valueColor: AppColors.success,
          ),
          const SizedBox(height: 6),
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
            decoration: BoxDecoration(
              gradient: booking.isFullyPaid
                  ? const LinearGradient(
                      colors: [Color(0xFFE5F8F0), Color(0xFFF1FCF7)],
                    )
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFEEEAFE), Color(0xFFFDEBF4)],
                    ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Remaining balance',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.8,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        booking.isFullyPaid
                            ? 'Settled in full'
                            : 'Calculated automatically',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.inkMuted,
                          fontSize: 10.8,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  AppFormatters.currency(booking.remainingBalance),
                  key: const ValueKey('details_remaining_balance'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                    color: booking.isFullyPaid
                        ? AppColors.success
                        : AppColors.purple,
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

class _AmountRow extends StatelessWidget {
  const _AmountRow({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.inkMuted,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
              color: valueColor ?? AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}

class _InformationCard extends StatelessWidget {
  const _InformationCard({
    required this.booking,
    required this.today,
    required this.status,
  });

  final Booking booking;
  final DateTime today;
  final PaymentStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phone = booking.clientPhone?.trim();
    final notes = booking.notes.trim();

    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.pinkSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.event_note_rounded,
                  color: AppColors.pinkDeep,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Booking information',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _InfoRow(
            icon: Icons.event_available_rounded,
            iconColor: AppColors.purple,
            iconBackground: AppColors.purpleSoft,
            label: 'Event date',
            value: AppFormatters.fullDate(booking.eventDate),
            helper: AppFormatters.relativeDay(booking.eventDate, today),
          ),
          const Divider(height: 1),
          _InfoRow(
            icon: Icons.alarm_rounded,
            iconColor: status == PaymentStatus.overdue
                ? AppColors.danger
                : AppColors.pinkDeep,
            iconBackground: status == PaymentStatus.overdue
                ? AppColors.dangerSoft
                : AppColors.pinkSoft,
            label: 'Payment deadline',
            value: AppFormatters.fullDate(booking.dueDate),
            helper: booking.isFullyPaid
                ? 'Paid before/on this date'
                : AppFormatters.deadlineLabel(booking.dueDate, today),
            helperColor: status == PaymentStatus.overdue
                ? AppColors.danger
                : null,
          ),
          const Divider(height: 1),
          _InfoRow(
            icon: booking.category.icon,
            iconColor: booking.category.color,
            iconBackground: booking.category.softColor,
            label: 'Category',
            value: booking.category.label,
            helper: booking.category.tagline,
          ),
          if (phone != null && phone.isNotEmpty) ...[
            const Divider(height: 1),
            _InfoRow(
              icon: Icons.phone_rounded,
              iconColor: const Color(0xFF2563EB),
              iconBackground: const Color(0xFFE8F0FF),
              label: 'Phone',
              value: phone,
            ),
          ],
          if (notes.isNotEmpty) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          Icons.sticky_note_2_outlined,
                          color: AppColors.inkMuted,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Notes',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.inkMuted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      notes,
                      key: const ValueKey('details_notes'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.navy,
                        height: 1.5,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.label,
    required this.value,
    this.helper,
    this.helperColor,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String label;
  final String value;
  final String? helper;
  final Color? helperColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconBackground,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.inkMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                if (helper != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    helper!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: helperColor ?? AppColors.inkMuted,
                      fontWeight: helperColor != null
                          ? FontWeight.w700
                          : FontWeight.w500,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentHistoryTile extends StatelessWidget {
  const _PaymentHistoryTile({
    super.key,
    required this.payment,
    required this.isLast,
  });

  final Payment payment;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final note = payment.note?.trim();
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 8 : 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 34,
                height: 34,
                margin: const EdgeInsets.only(top: 8),
                decoration: BoxDecoration(
                  color: payment.isAdvance
                      ? AppColors.purpleSoft
                      : AppColors.successSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  payment.isAdvance
                      ? Icons.savings_rounded
                      : Icons.check_rounded,
                  size: 17,
                  color: payment.isAdvance
                      ? AppColors.purple
                      : AppColors.success,
                ),
              ),
              if (!isLast)
                Container(width: 2, height: 42, color: AppColors.border),
            ],
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              payment.label,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              AppFormatters.weekdayDateYear(payment.paidOn),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.inkMuted,
                                fontSize: 11.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '+ ${AppFormatters.currency(payment.amount)}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: AppColors.success,
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ],
                  ),
                  if (note != null && note.isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        note,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.navySoft,
                          fontSize: 11.8,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet for recording an additional payment against a booking.
class _RecordPaymentSheet extends StatefulWidget {
  const _RecordPaymentSheet({required this.bookingId});

  final int bookingId;

  @override
  State<_RecordPaymentSheet> createState() => _RecordPaymentSheetState();
}

class _RecordPaymentSheetState extends State<_RecordPaymentSheet> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  DateTime? _paidOn;
  String? _amountError;
  bool _saving = false;

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _fillFullBalance(double remaining) {
    _amountController.text = AppFormatters.amountInput(remaining);
    _amountController.selection = TextSelection.collapsed(
      offset: _amountController.text.length,
    );
    setState(() => _amountError = null);
  }

  Future<void> _pickDate(DateTime today) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDatePicker(
      context: context,
      initialDate: _paidOn ?? today,
      firstDate: DateTime(2000),
      lastDate: today,
      helpText: 'Payment date',
    );
    if (picked == null || !mounted) return;
    setState(() => _paidOn = picked.dateOnly);
  }

  Future<void> _save(
    AppController controller,
    Booking booking,
    DateTime today,
  ) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final amount = AppFormatters.parseAmount(_amountController.text);
    final date = _paidOn ?? today;

    if (amount == null || !amount.isFinite || amount <= 0) {
      setState(
        () => _amountError = 'Enter a payment amount greater than zero.',
      );
      return;
    }
    final rounded = roundMoney(amount);
    if (rounded > booking.remainingBalance + kMoneyEpsilon) {
      setState(
        () => _amountError =
            'Payment cannot be more than ${AppFormatters.currency(booking.remainingBalance)} remaining.',
      );
      return;
    }
    if (date.isAfter(today)) {
      setState(
        () => _amountError = 'The payment date cannot be in the future.',
      );
      return;
    }

    setState(() {
      _amountError = null;
      _saving = true;
    });
    try {
      await controller.addPayment(
        bookingId: booking.id!,
        amount: rounded,
        paidOn: date,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PaymentValidationException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _amountError = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackBar(
        context,
        "We couldn't save this payment. Please try again.",
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final booking = controller.findBooking(widget.bookingId);
    if (booking == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final today = controller.today;
    final remaining = booking.remainingBalance;
    final date = _paidOn ?? today;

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
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: AppColors.purplePinkGradient,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.add_card_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Record a payment',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${booking.clientName} • ${AppFormatters.currency(remaining)} remaining',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              TextFormField(
                key: const ValueKey('payment_amount_field'),
                controller: _amountController,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                inputFormatters: [AmountInputFormatter()],
                onChanged: (_) {
                  if (_amountError != null) setState(() => _amountError = null);
                },
                decoration: InputDecoration(
                  labelText: 'Amount received *',
                  hintText: 'e.g. 25000',
                  prefixText: '₹ ',
                  prefixStyle: const TextStyle(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                  prefixIcon: const Icon(Icons.currency_rupee_rounded),
                  helperText:
                      'Up to ${AppFormatters.currency(remaining)} can be recorded',
                  errorText: _amountError,
                  suffixIcon: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: TextButton(
                      key: const ValueKey('payment_full_balance'),
                      onPressed: _saving
                          ? null
                          : () => _fillFullBalance(remaining),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Full balance',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _PaymentDateField(
                key: const ValueKey('payment_date_field'),
                value: AppFormatters.fullDate(date),
                helper: date.isSameDate(today)
                    ? 'Today'
                    : AppFormatters.weekdayDateYear(date),
                onTap: _saving ? null : () => _pickDate(today),
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const ValueKey('payment_note_field'),
                controller: _noteController,
                maxLength: 120,
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Reference or note (optional)',
                  hintText: 'e.g. UPI, cash, cheque no.',
                  prefixIcon: Icon(Icons.notes_rounded),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 18),
              GradientButton(
                key: const ValueKey('payment_save_button'),
                label: 'Save payment',
                icon: Icons.check_rounded,
                isLoading: _saving,
                onPressed: _saving
                    ? null
                    : () => _save(controller, booking, today),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  'The balance and payment status update automatically.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.inkFaint,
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

class _PaymentDateField extends StatelessWidget {
  const _PaymentDateField({
    super.key,
    required this.value,
    required this.helper,
    required this.onTap,
  });

  final String value;
  final String helper;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.purpleSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.event_available_rounded,
                  color: AppColors.purple,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payment date',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.inkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Icon(
                    Icons.edit_calendar_rounded,
                    color: AppColors.inkFaint,
                    size: 19,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    helper,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.purple,
                      fontWeight: FontWeight.w700,
                      fontSize: 10.5,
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
