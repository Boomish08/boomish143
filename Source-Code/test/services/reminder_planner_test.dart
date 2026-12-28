import 'package:flutter_test/flutter_test.dart';
import 'package:notifyloop/core/utils/date_x.dart';
import 'package:notifyloop/data/models/booking.dart';
import 'package:notifyloop/data/models/reminder_preferences.dart';
import 'package:notifyloop/services/reminder_planner.dart';

import '../support/test_harness.dart';

void main() {
  // Monday, 28 December 2026, 10:00 local time.
  final now = DateTime(2026, 12, 28, 10);
  const defaults = ReminderPreferences.defaults;

  List<ReminderPlan> plan(
    List<Booking> bookings, {
    ReminderPreferences prefs = defaults,
    DateTime? at,
  }) {
    return ReminderPlanner.plan(
      bookings: bookings,
      preferences: prefs,
      now: at ?? now,
    );
  }

  test('ids are deterministic per booking and reminder kind', () {
    expect(ReminderPlanner.eventIdFor(5), 100005);
    expect(ReminderPlanner.paymentIdFor(5), 200005);
    expect(
      ReminderPlanner.eventIdFor(1),
      isNot(ReminderPlanner.paymentIdFor(1)),
    );
    expect(ReminderPlanner.testNotificationId, 999999);
  });

  test(
    'default preferences schedule event 1 day before and payment 3 days before',
    () {
      final booking = makeBooking(
        id: 7,
        clientName: 'Aarav & Meera',
        eventTitle: 'Grand Ballroom Wedding',
        eventDate: DateTime(2026, 12, 30),
        dueDate: DateTime(2027, 1, 5),
        totalPrice: 100000,
        payments: [makePayment(amount: 25000)],
      );

      final plans = plan([booking]);
      expect(plans, hasLength(2));

      final event = plans.singleWhere((p) => p.kind == ReminderKind.event);
      expect(event.id, 100007);
      expect(event.bookingId, 7);
      expect(event.triggerAt, DateTime(2026, 12, 29, 9));
      expect(event.title, 'Upcoming event: Aarav & Meera');
      expect(event.body, contains('Grand Ballroom Wedding'));
      expect(event.body, contains('Wed, 30 Dec'));
      expect(event.body, contains('(in 2 days)'));
      expect(event.payload, 'booking:7:event');

      final payment = plans.singleWhere((p) => p.kind == ReminderKind.payment);
      expect(payment.id, 200007);
      expect(payment.triggerAt, DateTime(2027, 1, 2, 9));
      expect(payment.title, 'Payment due: Aarav & Meera');
      expect(payment.body, contains('₹75,000'));
      expect(payment.body, contains('Grand Ballroom Wedding'));
      expect(payment.body, contains('Due in 8 days'));
      expect(payment.body, contains('Tue, 5 Jan'));
      expect(payment.payload, 'booking:7:payment');
    },
  );

  test('plans are sorted by trigger time and then id', () {
    final bookings = [
      makeBooking(
        id: 3,
        eventDate: DateTime(2027, 1, 10),
        dueDate: DateTime(2027, 2, 1),
      ),
      makeBooking(
        id: 1,
        eventDate: DateTime(2026, 12, 30),
        dueDate: DateTime(2027, 1, 20),
      ),
      makeBooking(
        id: 2,
        eventDate: DateTime(2027, 1, 30),
        dueDate: DateTime(2027, 1, 3),
      ),
    ];

    final plans = plan(bookings);
    expect(plans.map((p) => '${p.kind.name}:${p.bookingId}').toList(), [
      'event:1', // Dec 29 09:00
      'payment:2', // Dec 31 09:00
      'event:3', // Jan 9 09:00
      'payment:1', // Jan 17 09:00
      'event:2', // Jan 29 09:00
      'payment:3', // Jan 29 09:00 (same time, lower id first)
    ]);
  });

  test('uses fallback now + 5 minutes when preferred moment passed but target is today', () {
    final booking = makeBooking(
      id: 4,
      eventDate: DateTime(2026, 12, 28),
      dueDate: DateTime(2026, 12, 28),
    );
    final plans = plan([booking]);
    expect(plans, hasLength(2));
    for (final reminder in plans) {
      expect(reminder.triggerAt, now.add(const Duration(minutes: 5)));
    }
  });

  test('uses fallback for an overdue-today deadline and a tomorrow event with passed lead', () {
    final booking = makeBooking(
      id: 4,
      eventDate: DateTime(2026, 12, 29), // preferred was today 09:00 -> passed
      dueDate: DateTime(2026, 12, 29), // lead 3 -> preferred Dec 26 -> passed
    );
    final plans = plan([booking]);
    expect(plans, hasLength(2));
    expect(
      plans.every((p) => p.triggerAt == now.add(const Duration(minutes: 5))),
      isTrue,
    );
  });

  test('skips events in the past and overdue deadlines in the past', () {
    final booking = makeBooking(
      id: 5,
      eventDate: DateTime(2026, 12, 27),
      dueDate: DateTime(2026, 12, 27),
    );
    expect(plan([booking]), isEmpty);
  });

  test(
    'skips payment reminders for fully paid bookings but keeps event reminders',
    () {
      final booking = makeBooking(
        id: 6,
        totalPrice: 10000,
        payments: [makePayment(amount: 10000)],
        eventDate: DateTime(2026, 12, 30),
        dueDate: DateTime(2027, 1, 5),
      );
      final plans = plan([booking]);
      expect(plans.map((p) => p.kind), [ReminderKind.event]);
    },
  );

  test('overdue-unpaid booking still gets no payment reminder', () {
    final booking = makeBooking(
      id: 8,
      totalPrice: 10000,
      dueDate: DateTime(2026, 12, 20),
      eventDate: DateTime(2027, 1, 10),
    );
    final plans = plan([booking]);
    expect(plans.map((p) => p.kind), [ReminderKind.event]);
  });

  test('bookings without an id are ignored', () {
    final booking = makeBooking(id: null, eventDate: DateTime(2026, 12, 30));
    expect(plan([booking]), isEmpty);
  });

  test('master switch off returns no plans', () {
    final booking = makeBooking(id: 1, eventDate: DateTime(2026, 12, 30));
    expect(plan([booking], prefs: defaults.copyWith(enabled: false)), isEmpty);
  });

  test('individual reminder types can be disabled', () {
    final booking = makeBooking(
      id: 1,
      eventDate: DateTime(2026, 12, 30),
      dueDate: DateTime(2027, 1, 5),
    );
    expect(
      plan([
        booking,
      ], prefs: defaults.copyWith(eventReminders: false)).map((p) => p.kind),
      [ReminderKind.payment],
    );
    expect(
      plan([
        booking,
      ], prefs: defaults.copyWith(paymentReminders: false)).map((p) => p.kind),
      [ReminderKind.event],
    );
    expect(
      plan(
        [booking],
        prefs: defaults.copyWith(
          eventReminders: false,
          paymentReminders: false,
        ),
      ),
      isEmpty,
    );
  });

  test('custom lead days and reminder hour are honoured', () {
    final booking = makeBooking(
      id: 1,
      eventDate: DateTime(2027, 1, 4), // exactly 7 days ahead
      dueDate: DateTime(2026, 12, 30), // exactly 2 days ahead
      payments: [makePayment(amount: 1000)],
    );
    final prefs = defaults.copyWith(
      eventLeadDays: 7,
      paymentLeadDays: 2,
      reminderHour: 18,
    );
    final plans = plan([booking], prefs: prefs);

    final event = plans.singleWhere((p) => p.kind == ReminderKind.event);
    expect(
      event.triggerAt,
      DateTime(2026, 12, 28, 18),
    ); // today 18:00, still ahead
    final payment = plans.singleWhere((p) => p.kind == ReminderKind.payment);
    expect(payment.triggerAt, DateTime(2026, 12, 28, 18));
  });

  test(
    'preferred time exactly equal to now is treated as passed (fallback)',
    () {
      final at = DateTime(2026, 12, 28, 9);
      final booking = makeBooking(
        id: 1,
        eventDate: DateTime(2026, 12, 29), // preferred today 09:00 == now
        payments: [makePayment(amount: 1000)],
        dueDate: DateTime(2026, 12, 29),
      );
      final plans = plan([booking], at: at);
      expect(plans, hasLength(2));
      expect(
        plans.every((p) => p.triggerAt == at.add(const Duration(minutes: 5))),
        isTrue,
      );
    },
  );

  test(
    'no fallback when now + 5 minutes crosses the end of the target day',
    () {
      final lateNow = DateTime(2026, 12, 28, 23, 58);
      final booking = makeBooking(
        id: 1,
        eventDate: DateTime(2026, 12, 28),
        dueDate: DateTime(2026, 12, 28),
      );
      expect(plan([booking], at: lateNow), isEmpty);
    },
  );

  test('fallback for an event today just before midnight still fits before day end', () {
    final at = DateTime(2026, 12, 28, 23, 50);
    final booking = makeBooking(
      id: 1,
      eventDate: DateTime(2026, 12, 28),
      dueDate: DateTime(2026, 12, 10),
    );
    final plans = plan([booking], at: at);
    expect(plans, hasLength(1));
    expect(plans.single.triggerAt, DateTime(2026, 12, 28, 23, 55));
  });

  test('fallback triggers before the end of a tomorrow target even when preferred passed', () {
    final at = DateTime(2026, 12, 28, 23, 58);
    final booking = makeBooking(
      id: 1,
      eventDate: DateTime(2026, 12, 29),
      dueDate: DateTime(2027, 2, 1),
    );
    final plans = plan([booking], at: at);
    final event = plans.singleWhere((p) => p.kind == ReminderKind.event);
    expect(event.triggerAt, DateTime(2026, 12, 29, 0, 3));
    expect(event.triggerAt.isBefore(endOfDay(DateTime(2026, 12, 29))), isTrue);
  });
}
