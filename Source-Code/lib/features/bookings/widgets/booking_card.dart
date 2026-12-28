import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/category_avatar.dart';
import '../../../core/widgets/surface_card.dart';
import '../../../data/models/booking.dart';
import '../../../data/models/booking_category.dart';
import '../../../data/models/payment_status.dart';

enum _BookingAction { edit, delete }

/// Rich booking card used on the Bookings tab: category, client, event date,
/// payment status, remaining balance and edit/delete actions.
class BookingCard extends StatelessWidget {
  const BookingCard({
    super.key,
    required this.booking,
    required this.today,
    required this.onTap,
    this.onEdit,
    this.onDelete,
    this.showActions = true,
  });

  final Booking booking;
  final DateTime today;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool showActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = booking.statusOn(today);
    final id = booking.id ?? 0;
    final showMenu = showActions && (onEdit != null || onDelete != null);

    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 16),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: CategoryAvatar(category: booking.category, size: 52),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            booking.clientName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ),
                      if (showMenu)
                        SizedBox(
                          width: 34,
                          height: 30,
                          child: PopupMenuButton<_BookingAction>(
                            key: ValueKey('booking_menu_$id'),
                            padding: EdgeInsets.zero,
                            tooltip: 'Booking options',
                            icon: const Icon(
                              Icons.more_horiz_rounded,
                              color: AppColors.inkMuted,
                              size: 22,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            color: Colors.white,
                            surfaceTintColor: Colors.transparent,
                            elevation: 6,
                            constraints: const BoxConstraints(minWidth: 176),
                            onSelected: (action) {
                              if (action == _BookingAction.edit) onEdit?.call();
                              if (action == _BookingAction.delete) {
                                onDelete?.call();
                              }
                            },
                            itemBuilder: (context) => [
                              PopupMenuItem<_BookingAction>(
                                value: _BookingAction.edit,
                                child: const _MenuRow(
                                  icon: Icons.edit_rounded,
                                  color: AppColors.navy,
                                  label: 'Edit booking',
                                ),
                              ),
                              PopupMenuItem<_BookingAction>(
                                value: _BookingAction.delete,
                                child: const _MenuRow(
                                  icon: Icons.delete_outline_rounded,
                                  color: AppColors.danger,
                                  label: 'Delete booking',
                                  textColor: AppColors.danger,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  Text(
                    booking.eventTitle?.trim().isNotEmpty == true
                        ? booking.eventTitle!
                        : booking.category.tagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.inkMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      InfoPill(
                        label: AppFormatters.weekdayDateYear(booking.eventDate),
                        icon: Icons.calendar_today_rounded,
                        background: AppColors.surfaceMuted,
                        foreground: AppColors.navySoft,
                      ),
                      InfoPill(
                        label: booking.category.shortLabel,
                        background: booking.category.softColor,
                        foreground: booking.category.color,
                      ),
                      StatusBadge(status: status),
                    ],
                  ),
                  const SizedBox(height: 13),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(100),
                    child: LinearProgressIndicator(
                      value: booking.paidFraction,
                      minHeight: 6,
                      backgroundColor: const Color(0xFFF0F2F9),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        status == PaymentStatus.overdue
                            ? AppColors.danger
                            : status == PaymentStatus.paid
                            ? AppColors.success
                            : AppColors.purple,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Paid ${AppFormatters.currency(booking.totalPaid)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.inkMuted,
                            fontWeight: FontWeight.w600,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        booking.isFullyPaid
                            ? 'Fully settled'
                            : '${AppFormatters.currency(booking.remainingBalance)} due',
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: booking.isFullyPaid
                              ? AppColors.success
                              : status == PaymentStatus.overdue
                              ? AppColors.danger
                              : AppColors.navy,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.color,
    required this.label,
    this.textColor,
  });

  final IconData icon;
  final Color color;
  final String label;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: color),
        const SizedBox(width: 10),
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: textColor ?? AppColors.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
