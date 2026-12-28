import 'package:flutter_test/flutter_test.dart';
import 'package:notifyloop/core/utils/date_x.dart';
import 'package:notifyloop/core/utils/formatters.dart';
import 'package:notifyloop/data/models/booking.dart';
import 'package:notifyloop/data/models/booking_category.dart';
import 'package:notifyloop/data/models/payment.dart';
import 'package:notifyloop/data/models/payment_status.dart';

import '../support/test_harness.dart';

void main() {
  group('Booking balances', () {
    test('calculates paid, advance and remaining from payments', () {
      final booking = makeBooking(
        totalPrice: 100000,
        payments: [
          makePayment(
            amount: 25000,
            label: Payment.advanceLabel,
            paidOn: DateTime(2026, 12, 1),
          ),
          makePayment(
            amount: 15000,
            note: 'UPI',
            paidOn: DateTime(2026, 12, 10),
          ),
        ],
      );

      expect(booking.totalPaid, 40000);
      expect(booking.advancePaid, 25000);
      expect(booking.remainingBalance, 60000);
      expect(booking.isFullyPaid, isFalse);
      expect(booking.paidFraction, closeTo(0.4, 1e-9));
    });

    test('remaining balance never goes negative and fraction caps at 1', () {
      final booking = makeBooking(
        totalPrice: 1000,
        payments: [makePayment(amount: 1000.01)],
      );

      expect(booking.remainingBalance, 0);
      expect(booking.isFullyPaid, isTrue);
      expect(booking.paidFraction, 1);
    });

    test('handles decimal precision without floating point drift', () {
      final booking = makeBooking(
        totalPrice: 0.3,
        payments: [makePayment(amount: 0.1), makePayment(amount: 0.2)],
      );

      expect(booking.totalPaid, 0.3);
      expect(booking.remainingBalance, 0);
      expect(booking.isFullyPaid, isTrue);
    });

    test('zero-priced booking has zero fraction', () {
      final booking = makeBooking(totalPrice: 0);
      expect(booking.paidFraction, 0);
    });

    test('advancePaid counts only advance-labelled payments', () {
      final booking = makeBooking(
        totalPrice: 5000,
        payments: [
          makePayment(amount: 2000, label: Payment.advanceLabel),
          makePayment(amount: 500, label: Payment.paymentLabel),
        ],
      );
      expect(booking.advancePaid, 2000);
      expect(booking.totalPaid, 2500);
    });
  });

  group('Booking.statusOn', () {
    final today = DateTime(2026, 12, 28);

    test('Paid when total is received, even after the deadline', () {
      final booking = makeBooking(
        totalPrice: 10000,
        dueDate: DateTime(2026, 12, 1),
        payments: [makePayment(amount: 10000)],
      );
      expect(booking.statusOn(today), PaymentStatus.paid);
    });

    test('Partially Paid when some money is received before the deadline', () {
      final booking = makeBooking(
        totalPrice: 10000,
        dueDate: DateTime(2026, 12, 28),
        payments: [makePayment(amount: 4000)],
      );
      expect(booking.statusOn(today), PaymentStatus.partiallyPaid);
    });

    test(
      'Unpaid when nothing is received and the deadline is today or later',
      () {
        final dueToday = makeBooking(
          totalPrice: 10000,
          dueDate: DateTime(2026, 12, 28),
        );
        final dueLater = makeBooking(
          totalPrice: 10000,
          dueDate: DateTime(2026, 12, 29),
        );
        expect(dueToday.statusOn(today), PaymentStatus.unpaid);
        expect(dueLater.statusOn(today), PaymentStatus.unpaid);
      },
    );

    test('Overdue when the deadline passed and a balance remains', () {
      final unpaid = makeBooking(
        totalPrice: 10000,
        dueDate: DateTime(2026, 12, 27),
      );
      final partial = makeBooking(
        totalPrice: 10000,
        dueDate: DateTime(2026, 12, 27),
        payments: [makePayment(amount: 9000)],
      );
      expect(unpaid.statusOn(today), PaymentStatus.overdue);
      expect(partial.statusOn(today), PaymentStatus.overdue);
    });

    test('status labels and derived display fields', () {
      expect(PaymentStatus.paid.label, 'Paid');
      expect(PaymentStatus.partiallyPaid.label, 'Partially Paid');
      expect(PaymentStatus.unpaid.label, 'Unpaid');
      expect(PaymentStatus.overdue.label, 'Overdue');

      final fallback = makeBooking(
        eventTitle: null,
        category: BookingCategory.corporate,
      );
      expect(fallback.displayTitle, 'Corporate booking');
      final titled = makeBooking(eventTitle: '  Annual Gala  ');
      expect(titled.displayTitle, 'Annual Gala');
      final blankTitle = makeBooking(
        eventTitle: '   ',
        category: BookingCategory.party,
      );
      expect(blankTitle.displayTitle, 'Party booking');
    });

    test('paymentsNewestFirst sorts by date then id descending', () {
      final booking = makeBooking(
        payments: [
          makePayment(id: 1, amount: 100, paidOn: DateTime(2026, 12, 1)),
          makePayment(id: 2, amount: 200, paidOn: DateTime(2026, 12, 5)),
          makePayment(id: 3, amount: 300, paidOn: DateTime(2026, 12, 5)),
        ],
      );
      expect(booking.paymentsNewestFirst.map((p) => p.id), [3, 2, 1]);
      // Original list is untouched.
      expect(booking.payments.map((p) => p.id), [1, 2, 3]);
    });
  });

  group('Booking.copyWith', () {
    test('can clear nullable fields explicitly and keep others', () {
      final original = makeBooking(
        clientPhone: '+91 99999',
        eventTitle: 'Gala',
      );
      final cleared = original.copyWith(
        clientPhone: null,
        eventTitle: null,
        clientName: 'New Name',
        totalPrice: 500,
      );
      expect(cleared.clientPhone, isNull);
      expect(cleared.eventTitle, isNull);
      expect(cleared.clientName, 'New Name');
      expect(cleared.totalPrice, 500);
      expect(cleared.eventDate, original.eventDate);
      expect(cleared.payments, original.payments);
    });
  });

  group('BookingFilter', () {
    final today = DateTime(2026, 12, 28);
    final wedding = makeBooking(
      id: 1,
      clientName: 'Aarav & Meera',
      clientPhone: '+91 98765 43210',
      eventTitle: 'Grand Ballroom Wedding',
      category: BookingCategory.wedding,
      eventDate: DateTime(2026, 12, 31),
      dueDate: DateTime(2027, 1, 5),
      totalPrice: 100000,
      payments: [makePayment(amount: 100000)],
    );
    final birthday = makeBooking(
      id: 2,
      clientName: "Riya's 25th",
      clientPhone: '9999999999',
      eventTitle: 'Rooftop Birthday',
      category: BookingCategory.birthday,
      eventDate: DateTime(2027, 1, 24),
      dueDate: DateTime(2026, 12, 20),
      totalPrice: 32000,
      payments: [makePayment(amount: 12000)],
    );
    final corporate = makeBooking(
      id: 3,
      clientName: 'Nimbus Tech',
      clientPhone: null,
      eventTitle: 'Annual Summit',
      category: BookingCategory.corporate,
      eventDate: DateTime(2026, 11, 15),
      dueDate: DateTime(2026, 12, 30),
      totalPrice: 50000,
    );

    test('empty filter matches everything', () {
      const filter = BookingFilter();
      expect(filter.isEmpty, isTrue);
      expect(filter.activeFilterCount, 0);
      expect(filter.matches(wedding, today), isTrue);
    });

    test('query searches client, event title and phone case-insensitively', () {
      expect(
        const BookingFilter(query: 'aarav').matches(wedding, today),
        isTrue,
      );
      expect(
        const BookingFilter(query: 'BALLROOM').matches(wedding, today),
        isTrue,
      );
      expect(
        const BookingFilter(query: '98765').matches(wedding, today),
        isTrue,
      );
      expect(
        const BookingFilter(query: '98765').matches(birthday, today),
        isFalse,
      );
      expect(
        const BookingFilter(query: '  riya ').matches(birthday, today),
        isTrue,
      );
    });

    test('category filter', () {
      const filter = BookingFilter(category: BookingCategory.birthday);
      expect(filter.matches(birthday, today), isTrue);
      expect(filter.matches(wedding, today), isFalse);
      expect(filter.activeFilterCount, 1);
    });

    test('status filter uses derived status on today', () {
      expect(
        const BookingFilter(status: PaymentStatus.paid).matches(wedding, today),
        isTrue,
      );
      expect(
        const BookingFilter(status: PaymentStatus.overdue)
            .matches(birthday, today),
        isTrue,
      );
      expect(
        const BookingFilter(status: PaymentStatus.unpaid)
            .matches(corporate, today),
        isTrue,
      );
      expect(
        const BookingFilter(status: PaymentStatus.paid)
            .matches(corporate, today),
        isFalse,
      );
    });

    test('event date range is inclusive', () {
      final filter = BookingFilter(
        eventFrom: DateTime(2026, 12, 31),
        eventTo: DateTime(2027, 1, 24),
      );
      expect(filter.matches(wedding, today), isTrue);
      expect(filter.matches(birthday, today), isTrue);
      expect(filter.matches(corporate, today), isFalse);
      expect(filter.activeFilterCount, 1);
      expect(filter.hasDateRange, isTrue);
    });

    test('copyWith clears nullable criteria with explicit null', () {
      const base = BookingFilter(
        query: 'abc',
        category: BookingCategory.wedding,
        status: PaymentStatus.paid,
      );
      final cleared = base.copyWith(category: null, status: null);
      expect(cleared.query, 'abc');
      expect(cleared.category, isNull);
      expect(cleared.status, isNull);
      expect(cleared.activeFilterCount, 0);
      expect(cleared.isEmpty, isFalse); // still has a query
    });
  });

  group('Formatters', () {
    test('formats INR currency in Indian grouping', () {
      expect(AppFormatters.currency(175000), contains('₹'));
      expect(AppFormatters.currency(175000), contains('1,75,000'));
      expect(AppFormatters.currency(1234.5), contains('1,234.50'));
      expect(AppFormatters.currency(0), contains('₹0'));
    });

    test('amountInput and parseAmount round-trip', () {
      expect(AppFormatters.amountInput(75000), '75000');
      expect(AppFormatters.amountInput(1250.5), '1250.50');
      expect(AppFormatters.parseAmount('₹ 75,000'), 75000);
      expect(AppFormatters.parseAmount(' 1,20,000.50 '), 120000.5);
      expect(AppFormatters.parseAmount(''), isNull);
      expect(AppFormatters.parseAmount('abc'), isNull);
      expect(AppFormatters.amountPlain(1234.5), '1234.50');
      expect(AppFormatters.roundToTwo(10.005), closeTo(10.01, 1e-9));
    });

    test('relative day and deadline labels', () {
      final today = DateTime(2026, 12, 28);
      expect(AppFormatters.relativeDay(today, today), 'Today');
      expect(
        AppFormatters.relativeDay(DateTime(2026, 12, 29), today),
        'Tomorrow',
      );
      expect(
        AppFormatters.relativeDay(DateTime(2026, 12, 27), today),
        'Yesterday',
      );
      expect(
        AppFormatters.relativeDay(DateTime(2027, 1, 2), today),
        'In 5 days',
      );
      expect(
        AppFormatters.relativeDay(DateTime(2026, 12, 25), today),
        '3 days ago',
      );

      expect(AppFormatters.deadlineLabel(today, today), 'Due today');
      expect(
        AppFormatters.deadlineLabel(DateTime(2026, 12, 29), today),
        'Due tomorrow',
      );
      expect(
        AppFormatters.deadlineLabel(DateTime(2026, 12, 31), today),
        'Due in 3 days',
      );
      expect(
        AppFormatters.deadlineLabel(DateTime(2026, 12, 27), today),
        'Overdue by 1 day',
      );
      expect(
        AppFormatters.deadlineLabel(DateTime(2026, 12, 20), today),
        'Overdue by 8 days',
      );
    });

    test('greetings by hour and compact numbers', () {
      expect(AppFormatters.greeting(DateTime(2026, 12, 28, 9)), 'Good morning');
      expect(
        AppFormatters.greeting(DateTime(2026, 12, 28, 12)),
        'Good afternoon',
      );
      expect(
        AppFormatters.greeting(DateTime(2026, 12, 28, 17)),
        'Good evening',
      );
      expect(
        AppFormatters.greeting(DateTime(2026, 12, 28, 23, 59)),
        'Good evening',
      );
      expect(AppFormatters.compactNumber(1000), '1k');
      expect(AppFormatters.compactNumber(150000), '1.5 L');
      expect(AppFormatters.compactNumber(20000000), '2 Cr');
      expect(AppFormatters.compactNumber(950), '950');
    });

    test('ISO date and file stamp formatting', () {
      final date = DateTime(2026, 1, 5, 9, 7, 3);
      expect(AppFormatters.isoDate(date), '2026-01-05');
      expect(AppFormatters.fileStamp(date), '20260105-090703');
      expect(AppFormatters.shortDate(date), '5 Jan 2026');
      expect(AppFormatters.weekdayDate(date), 'Mon, 5 Jan');
      expect(AppFormatters.monthYear(date), 'January 2026');
      expect(AppFormatters.time(DateTime(2026, 1, 5, 21, 5)), '9:05 PM');
    });
  });

  group('Date helpers', () {
    test('dateOnly and comparisons', () {
      final withTime = DateTime(2026, 12, 28, 15, 30, 45);
      expect(withTime.dateOnly, DateTime(2026, 12, 28));
      expect(
        DateTime(2026, 12, 28, 1).isSameDate(DateTime(2026, 12, 28, 23)),
        isTrue,
      );
      expect(
        DateTime(2026, 12, 27).isBeforeDate(DateTime(2026, 12, 28)),
        isTrue,
      );
      expect(
        DateTime(2026, 12, 28).isAfterDate(DateTime(2026, 12, 28)),
        isFalse,
      );
    });

    test('daysBetween is calendar-exact across month and year boundaries', () {
      expect(daysBetween(DateTime(2026, 12, 28), DateTime(2027, 1, 2)), 5);
      expect(daysBetween(DateTime(2026, 12, 31), DateTime(2027, 1, 1)), 1);
      expect(daysBetween(DateTime(2027, 1, 2), DateTime(2026, 12, 28)), -5);
      expect(
        daysBetween(
          DateTime(2026, 12, 28, 23, 59),
          DateTime(2026, 12, 29, 0, 1),
        ),
        1,
      );
    });

    test('month arithmetic and weekday helpers', () {
      expect(addCalendarDays(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 1));
      expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 1));
      expect(addMonths(DateTime(2026, 1, 15), -1), DateTime(2025, 12, 1));
      expect(monthStart(DateTime(2026, 12, 28, 10)), DateTime(2026, 12, 1));
      expect(daysInMonth(2028, 2), 29);
      expect(daysInMonth(2026, 2), 28);
      expect(daysInMonth(2026, 12), 31);
      expect(mondayFirstWeekday(DateTime(2026, 12, 28)), 0); // Monday
      expect(mondayFirstWeekday(DateTime(2027, 1, 3)), 6); // Sunday
    });
  });
}
