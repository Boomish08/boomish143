import '../core/utils/date_x.dart';
import '../core/utils/formatters.dart';
import '../data/models/booking.dart';
import '../data/models/reminder_preferences.dart';

enum ReminderKind { event, payment }

/// A single local notification that should be scheduled.
class ReminderPlan {
  const ReminderPlan({
    required this.id,
    required this.bookingId,
    required this.kind,
    required this.triggerAt,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final int bookingId;
  final ReminderKind kind;
  final DateTime triggerAt;
  final String title;
  final String body;
  final String payload;
}

/// Pure scheduling logic, kept separate from the Android plugin so it can be
/// unit-tested deterministically.
class ReminderPlanner {
  ReminderPlanner._();

  static const int eventIdBase = 100000;
  static const int paymentIdBase = 200000;
  static const int testNotificationId = 999999;

  /// When the preferred lead-time moment has already passed but the event or
  /// deadline is still ahead, nudge the user shortly after the app is opened.
  static const Duration fallbackDelay = Duration(minutes: 5);

  static int eventIdFor(int bookingId) => eventIdBase + bookingId;
  static int paymentIdFor(int bookingId) => paymentIdBase + bookingId;

  static List<ReminderPlan> plan({
    required List<Booking> bookings,
    required ReminderPreferences preferences,
    required DateTime now,
  }) {
    if (!preferences.enabled) return const [];

    final plans = <ReminderPlan>[];
    final today = now.dateOnly;

    for (final booking in bookings) {
      final bookingId = booking.id;
      if (bookingId == null) continue;

      if (preferences.eventReminders) {
        final trigger = _triggerAt(
          targetDate: booking.eventDate,
          leadDays: preferences.eventLeadDays,
          hour: preferences.reminderHour,
          now: now,
        );
        if (trigger != null) {
          final relative = AppFormatters.relativeDay(
            booking.eventDate,
            today,
          ).toLowerCase();
          plans.add(
            ReminderPlan(
              id: eventIdFor(bookingId),
              bookingId: bookingId,
              kind: ReminderKind.event,
              triggerAt: trigger,
              title: 'Upcoming event: ${booking.clientName}',
              body:
                  '${booking.displayTitle} is on ${AppFormatters.weekdayDate(booking.eventDate)} ($relative).',
              payload: 'booking:$bookingId:event',
            ),
          );
        }
      }

      if (preferences.paymentReminders && !booking.isFullyPaid) {
        final trigger = _triggerAt(
          targetDate: booking.dueDate,
          leadDays: preferences.paymentLeadDays,
          hour: preferences.reminderHour,
          now: now,
        );
        if (trigger != null) {
          plans.add(
            ReminderPlan(
              id: paymentIdFor(bookingId),
              bookingId: bookingId,
              kind: ReminderKind.payment,
              triggerAt: trigger,
              title: 'Payment due: ${booking.clientName}',
              body:
                  '${AppFormatters.currency(booking.remainingBalance)} remaining for ${booking.displayTitle}. '
                  '${AppFormatters.deadlineLabel(booking.dueDate, today)} (${AppFormatters.weekdayDate(booking.dueDate)}).',
              payload: 'booking:$bookingId:payment',
            ),
          );
        }
      }
    }

    plans.sort((a, b) {
      final byTime = a.triggerAt.compareTo(b.triggerAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return plans;
  }

  static DateTime? _triggerAt({
    required DateTime targetDate,
    required int leadDays,
    required int hour,
    required DateTime now,
  }) {
    final target = targetDate.dateOnly;
    final today = now.dateOnly;

    // Past events and overdue deadlines do not get a new reminder.
    if (target.isBefore(today)) return null;

    final preferred = DateTime(
      target.year,
      target.month,
      target.day - leadDays,
      hour,
    );
    if (preferred.isAfter(now)) return preferred;

    // The chosen lead-time moment has passed, but the occasion is still ahead.
    final fallback = now.add(fallbackDelay);
    if (fallback.isBefore(endOfDay(target))) return fallback;
    return null;
  }
}
