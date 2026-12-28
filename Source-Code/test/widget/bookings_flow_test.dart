import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notifyloop/data/models/booking_category.dart';
import 'package:notifyloop/data/models/payment.dart';
import 'package:notifyloop/data/models/payment_status.dart';
import 'package:notifyloop/features/bookings/booking_details_screen.dart';
import 'package:notifyloop/features/bookings/widgets/booking_card.dart';
import 'package:notifyloop/features/shell/main_shell.dart';

import '../support/pump.dart';
import '../support/test_harness.dart';

Future<void> _openBookingsTab(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Bookings'),
    ),
  );
  await settleUi(tester);
}

Future<void> _tapWhenVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

Future<void> _enterVisibleText(
  WidgetTester tester,
  Finder finder,
  String text,
) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
  await tester.enterText(finder, text);
  await tester.pump();
}

void main() {
  group('Dashboard & empty states', () {
    testWidgets('dashboard shows the zero state and can open the form', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);

      await pumpTestApp(tester, harness, home: const MainShell());
      await settleUi(tester);

      expect(find.text('Good morning'), findsOneWidget);
      expect(find.text('OUTSTANDING BALANCE'), findsOneWidget);
      expect(find.text('₹0'), findsWidgets);
      expect(find.text('Your first booking starts here'), findsOneWidget);
      expect(find.text('Add booking'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('dashboard_add_booking')));
      await settleUi(tester);
      expect(find.text('New booking'), findsOneWidget);
    });

    testWidgets('dashboard aggregates bookings and payments', (tester) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'Aarav & Meera',
          eventDate: DateTime(2026, 12, 31),
          dueDate: DateTime(2027, 1, 5),
          totalPrice: 100000,
        ),
        advancePayment: 20000,
      );
      await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'TechNova Summit',
          category: BookingCategory.corporate,
          eventTitle: 'Annual leadership offsite',
          eventDate: DateTime(2027, 1, 20),
          dueDate: DateTime(2026, 12, 20),
          totalPrice: 50000,
        ),
        advancePayment: 0,
      );

      await pumpTestApp(tester, harness, home: const MainShell());
      await settleUi(tester);

      // 100000 + 50000 total, 20000 collected, 130000 outstanding.
      expect(find.text('₹1,30,000'), findsWidgets);
      expect(find.text('₹20,000 collected'), findsOneWidget);
      expect(find.text('of ₹1,50,000'), findsOneWidget);
      expect(find.text('2 open'), findsOneWidget);
      expect(find.text('Aarav & Meera'), findsWidgets);
      expect(find.text('TechNova Summit'), findsWidgets);
      expect(find.text('Upcoming events'), findsWidgets);
      expect(find.text('Payment deadlines'), findsWidgets);
      expect(find.text('Your first booking starts here'), findsNothing);
    });
  });

  group('Bookings list', () {
    testWidgets('shows the empty state with a call to action', (tester) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);

      await pumpTestApp(tester, harness, home: const MainShell());
      await settleUi(tester);
      await _openBookingsTab(tester);

      expect(find.text('No bookings yet'), findsOneWidget);
      expect(find.text('Add your first booking'), findsOneWidget);
      expect(find.byKey(const ValueKey('bookings_search')), findsNothing);

      await tester.tap(find.text('Add your first booking'));
      await settleUi(tester);
      expect(find.text('New booking'), findsOneWidget);
    });

    testWidgets(
      'creates a booking through the form with validation, dates and an advance payment',
      (tester) async {
        final harness = await TestHarness.create();
        addTearDown(harness.dispose);

        await pumpTestApp(tester, harness, home: const MainShell());
        await settleUi(tester);
        await _openBookingsTab(tester);

        await tester.tap(find.text('Add your first booking'));
        await settleUi(tester);
        expect(find.text('New booking'), findsOneWidget);
        expect(find.text('Create booking'), findsOneWidget);

        // Saving an empty form surfaces inline validation messages.
        await _tapWhenVisible(
          tester,
          find.byKey(const ValueKey('booking_save_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Client name is required.'), findsOneWidget);
        expect(find.text('Enter the total price.'), findsOneWidget);
        expect(harness.controller.totalBookings, 0);

        // Fill client details.
        await tester.enterText(
          find.byKey(const ValueKey('booking_client_field')),
          '  Priya & Rohan  ',
        );
        await tester.enterText(
          find.byKey(const ValueKey('booking_phone_field')),
          '+91 98765 12345',
        );
        await tester.enterText(
          find.byKey(const ValueKey('booking_title_field')),
          'Beachside Sangeet',
        );
        await _tapWhenVisible(
          tester,
          find.byKey(const ValueKey('category_birthday')),
        );
        await tester.pumpAndSettle();

        // Pick future dates in December 2026 through the real date pickers.
        await _tapWhenVisible(
          tester,
          find.byKey(const ValueKey('booking_event_date_field')),
        );
        await settleUi(tester);
        expect(find.text('Select event date'), findsOneWidget);
        await tester.tap(find.text('31'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await settleUi(tester);
        expect(find.text('Thursday, 31 December 2026'), findsOneWidget);

        await _tapWhenVisible(
          tester,
          find.byKey(const ValueKey('booking_due_date_field')),
        );
        await settleUi(tester);
        expect(find.text('Select payment deadline'), findsOneWidget);
        await tester.tap(find.text('31'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await settleUi(tester);
        // Event date and deadline both show 31 December 2026.
        expect(find.text('Thursday, 31 December 2026'), findsNWidgets(2));

        // Payments: live preview updates as amounts are typed.
        expect(find.text('₹0'), findsWidgets);
        await tester.enterText(
          find.byKey(const ValueKey('booking_total_field')),
          '50000',
        );
        await tester.enterText(
          find.byKey(const ValueKey('booking_advance_field')),
          '15000',
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('booking_payment_preview')),
          findsOneWidget,
        );
        expect(find.text('Partially Paid'), findsOneWidget);
        expect(find.text('₹35,000'), findsWidgets);

        await tester.enterText(
          find.byKey(const ValueKey('booking_notes_field')),
          'Acoustic set at sunset.',
        );
        await tester.pump();

        await _tapWhenVisible(
          tester,
          find.byKey(const ValueKey('booking_save_button')),
        );
        await settleUi(tester);

        // Back on the Bookings tab with the new card.
        expect(find.byType(MainShell), findsOneWidget);
        expect(find.text('Booking created successfully.'), findsOneWidget);
        expect(harness.controller.totalBookings, 1);

        final created = harness.controller.bookings.single;
        expect(created.clientName, 'Priya & Rohan');
        expect(created.clientPhone, '+91 98765 12345');
        expect(created.eventTitle, 'Beachside Sangeet');
        expect(created.category, BookingCategory.birthday);
        expect(created.eventDate, DateTime(2026, 12, 31));
        expect(created.dueDate, DateTime(2026, 12, 31));
        expect(created.totalPrice, 50000);
        expect(created.notes, 'Acoustic set at sunset.');
        expect(created.totalPaid, 15000);
        expect(created.remainingBalance, 35000);
        expect(
          created.statusOn(harness.controller.today),
          PaymentStatus.partiallyPaid,
        );
        expect(created.payments, hasLength(1));
        expect(created.payments.single.label, Payment.advanceLabel);
        expect(created.payments.single.amount, 15000);

        expect(
          find.byKey(ValueKey('booking_card_${created.id}')),
          findsOneWidget,
        );
        expect(find.text('Priya & Rohan'), findsOneWidget);
        expect(find.text('Paid ₹15,000'), findsOneWidget);
        expect(find.text('₹35,000 due'), findsOneWidget);
        expect(find.text('Partially Paid'), findsOneWidget);

        // A reminder sync ran for the new booking.
        expect(harness.notifications.lastSyncBookings, hasLength(1));
      },
    );

    testWidgets('client-side validation rejects advance greater than total', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);

      await pumpTestApp(tester, harness, home: const MainShell());
      await settleUi(tester);
      await _openBookingsTab(tester);
      await tester.tap(find.text('Add your first booking'));
      await settleUi(tester);

      await tester.enterText(
        find.byKey(const ValueKey('booking_client_field')),
        'Riya',
      );
      await tester.enterText(
        find.byKey(const ValueKey('booking_total_field')),
        '20000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('booking_advance_field')),
        '25000',
      );
      await tester.pump();

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('booking_save_button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Advance cannot be more than the total price.'),
        findsOneWidget,
      );
      expect(harness.controller.totalBookings, 0);
      expect(find.text('New booking'), findsOneWidget);
    });

    testWidgets('seeded bookings render cards with the right statuses', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'Aarav & Meera',
          totalPrice: 100000,
          eventDate: DateTime(2026, 12, 31),
          dueDate: DateTime(2027, 1, 5),
        ),
        advancePayment: 20000,
      );
      await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'TechNova Summit',
          category: BookingCategory.corporate,
          totalPrice: 50000,
          eventDate: DateTime(2027, 1, 20),
          dueDate: DateTime(2026, 12, 20),
        ),
        advancePayment: 0,
      );
      await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'Riya Turns Five',
          category: BookingCategory.birthday,
          totalPrice: 20000,
          eventDate: DateTime(2026, 12, 30),
          dueDate: DateTime(2027, 1, 10),
        ),
        advancePayment: 20000,
      );

      await pumpTestApp(tester, harness, home: const MainShell());
      await settleUi(tester);
      await _openBookingsTab(tester);

      expect(find.byType(BookingCard), findsNWidgets(3));
      expect(find.text('3 bookings'), findsOneWidget);
      expect(find.text('Partially Paid'), findsOneWidget);
      expect(find.text('Overdue'), findsOneWidget);
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('₹80,000 due'), findsOneWidget);
      expect(find.text('₹50,000 due'), findsOneWidget);
      expect(find.text('Fully settled'), findsOneWidget);
    });
  });

  group('Search, quick chips and filter sheet', () {
    Future<TestHarness> seeded(WidgetTester tester) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'Aarav & Meera',
          category: BookingCategory.wedding,
          totalPrice: 100000,
          eventDate: DateTime(2026, 12, 31),
          dueDate: DateTime(2027, 1, 5),
        ),
        advancePayment: 20000,
      );
      await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'TechNova Summit',
          category: BookingCategory.corporate,
          eventTitle: 'Annual leadership offsite',
          totalPrice: 50000,
          eventDate: DateTime(2027, 1, 20),
          dueDate: DateTime(2026, 12, 20),
        ),
        advancePayment: 0,
      );
      await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'Riya Turns Five',
          category: BookingCategory.birthday,
          eventTitle: 'Jungle theme party',
          totalPrice: 20000,
          eventDate: DateTime(2026, 12, 30),
          dueDate: DateTime(2027, 1, 10),
        ),
        advancePayment: 20000,
      );
      await pumpTestApp(tester, harness, home: const MainShell());
      await settleUi(tester);
      await _openBookingsTab(tester);
      return harness;
    }

    testWidgets('search matches client, event title and phone', (tester) async {
      await seeded(tester);
      expect(find.byType(BookingCard), findsNWidgets(3));

      await tester.enterText(
        find.byKey(const ValueKey('bookings_search')),
        'technova',
      );
      await tester.pumpAndSettle();
      expect(find.byType(BookingCard), findsOneWidget);
      expect(find.text('TechNova Summit'), findsOneWidget);
      expect(find.text('1 booking'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('bookings_search')),
        'jungle',
      );
      await tester.pumpAndSettle();
      expect(find.byType(BookingCard), findsOneWidget);
      expect(find.text('Riya Turns Five'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('bookings_search')),
        '+91 98765 43210',
      );
      await tester.pumpAndSettle();
      expect(find.byType(BookingCard), findsNWidgets(3));

      // No matches shows the dedicated empty state.
      await tester.enterText(
        find.byKey(const ValueKey('bookings_search')),
        'zzz-nobody',
      );
      await tester.pumpAndSettle();
      expect(find.text('No bookings match'), findsOneWidget);
      expect(find.byType(BookingCard), findsNothing);

      await tester.tap(find.byKey(const ValueKey('bookings_search_clear')));
      await tester.pumpAndSettle();
      expect(find.byType(BookingCard), findsNWidgets(3));
    });

    testWidgets('quick category chips narrow the list and toggle off', (
      tester,
    ) async {
      await seeded(tester);

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('category_chip_birthday')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BookingCard), findsOneWidget);
      expect(find.text('Riya Turns Five'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('active_category_filter')),
        findsOneWidget,
      );

      // Tapping the chip again clears the category filter.
      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('category_chip_birthday')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BookingCard), findsNWidgets(3));
      expect(
        find.byKey(const ValueKey('active_category_filter')),
        findsNothing,
      );

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('category_chip_corporate')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BookingCard), findsOneWidget);
      expect(find.text('TechNova Summit'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('clear_all_filters')));
      await tester.pumpAndSettle();
      expect(find.byType(BookingCard), findsNWidgets(3));
    });

    testWidgets('filter sheet combines status and category filters', (
      tester,
    ) async {
      await seeded(tester);

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('bookings_filter_button')),
      );
      await settleUi(tester);
      expect(find.text('Filter bookings'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('filter_status_overdue')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('filter_category_corporate')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('filter_apply_button')));
      await settleUi(tester);

      expect(find.byType(BookingCard), findsOneWidget);
      expect(find.text('TechNova Summit'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('active_status_filter')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('active_category_filter')),
        findsOneWidget,
      );

      // Filter that excludes everything.
      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('bookings_filter_button')),
      );
      await settleUi(tester);
      await tester.tap(find.byKey(const ValueKey('filter_category_birthday')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('filter_apply_button')));
      await settleUi(tester);
      expect(find.text('No bookings match'), findsOneWidget);

      // Clearing from the active chips restores every card.
      await tester.tap(find.byKey(const ValueKey('clear_all_filters')));
      await settleUi(tester);
      expect(find.byType(BookingCard), findsNWidgets(3));
    });

    testWidgets('filter sheet reset restores defaults before applying', (
      tester,
    ) async {
      await seeded(tester);

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('bookings_filter_button')),
      );
      await settleUi(tester);
      await tester.tap(find.byKey(const ValueKey('filter_status_paid')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('filter_reset_button')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('filter_apply_button')));
      await settleUi(tester);

      expect(find.byType(BookingCard), findsNWidgets(3));
      expect(find.byKey(const ValueKey('active_status_filter')), findsNothing);
    });
  });

  group('Booking details', () {
    testWidgets('edit from details updates the booking and keeps payments', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      final id = await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'Aarav & Meera',
          totalPrice: 100000,
          dueDate: DateTime(2027, 1, 5),
        ),
        advancePayment: 20000,
      );

      await pumpTestApp(tester, harness, home: const MainShell());
      await settleUi(tester);
      await _openBookingsTab(tester);

      await _tapWhenVisible(tester, find.byKey(ValueKey('booking_card_$id')));
      await settleUi(tester);
      expect(find.byType(BookingDetailsScreen), findsOneWidget);
      expect(find.text('Booking details'), findsOneWidget);
      expect(find.text('Aarav & Meera'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('details_edit_button')));
      await settleUi(tester);
      expect(find.text('Edit booking'), findsOneWidget);
      expect(find.byKey(const ValueKey('booking_advance_field')), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('booking_client_field')),
        'Meera & Aarav',
      );
      await tester.enterText(
        find.byKey(const ValueKey('booking_total_field')),
        '120000',
      );
      await tester.pump();
      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('booking_save_button')),
      );
      await settleUi(tester);

      // Back on details, updated and rebuilt from the controller.
      expect(find.byType(BookingDetailsScreen), findsOneWidget);
      expect(find.text('Booking updated.'), findsOneWidget);
      expect(find.text('Meera & Aarav'), findsWidgets);
      expect(find.text('₹1,20,000'), findsWidgets);
      final updated = harness.controller.findBooking(id)!;
      expect(updated.clientName, 'Meera & Aarav');
      expect(updated.totalPrice, 120000);
      expect(updated.totalPaid, 20000);
      expect(updated.remainingBalance, 100000);
      expect(updated.payments, hasLength(1));

      // Deleting asks for confirmation first.
      await tester.tap(find.byKey(const ValueKey('details_delete_button')));
      await settleUi(tester);
      expect(find.text('Delete this booking?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settleUi(tester);
      expect(harness.controller.totalBookings, 1);
      expect(find.byType(BookingDetailsScreen), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('details_delete_button')));
      await settleUi(tester);
      await tester.tap(find.text('Delete booking'));
      await settleUi(tester);

      expect(harness.controller.totalBookings, 0);
      expect(find.byType(BookingDetailsScreen), findsNothing);
      expect(find.byType(MainShell), findsOneWidget);
      expect(find.text('Booking deleted.'), findsOneWidget);
      expect(find.text('No bookings yet'), findsOneWidget);
    });

    testWidgets('edit refuses a total below the amount already received', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      final id = await harness.controller.addBooking(
        booking: makeBooking(totalPrice: 100000),
        advancePayment: 60000,
      );

      await pumpTestApp(
        tester,
        harness,
        home: BookingDetailsScreen(bookingId: id),
      );
      await settleUi(tester);

      await tester.tap(find.byKey(const ValueKey('details_edit_button')));
      await settleUi(tester);

      await tester.enterText(
        find.byKey(const ValueKey('booking_total_field')),
        '50000',
      );
      await tester.pump();
      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('booking_save_button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Total cannot be less than ₹60,000 already received.'),
        findsOneWidget,
      );
      expect(harness.controller.findBooking(id)!.totalPrice, 100000);
      expect(find.text('Edit booking'), findsOneWidget);
    });

    testWidgets('delete from the card menu removes the booking', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      final id = await harness.controller.addBooking(
        booking: makeBooking(clientName: 'Menu Delete Client'),
        advancePayment: 0,
      );

      await pumpTestApp(tester, harness, home: const MainShell());
      await settleUi(tester);
      await _openBookingsTab(tester);

      await _tapWhenVisible(tester, find.byKey(ValueKey('booking_menu_$id')));
      await settleUi(tester);
      await tester.tap(find.text('Delete booking'));
      await settleUi(tester);
      expect(find.text('Delete this booking?'), findsOneWidget);

      // Confirm via the dialog's Delete button (the menu item is gone).
      await tester.tap(find.text('Delete'));
      await settleUi(tester);

      expect(harness.controller.totalBookings, 0);
      expect(find.text('No bookings yet'), findsOneWidget);
      expect(find.text('Booking deleted.'), findsOneWidget);
    });

    testWidgets('records partial and full payments with live balance updates', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      final id = await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'Aarav & Meera',
          totalPrice: 50000,
          dueDate: DateTime(2027, 1, 5),
        ),
        advancePayment: 10000,
      );

      await pumpTestApp(
        tester,
        harness,
        home: BookingDetailsScreen(bookingId: id),
      );
      await settleUi(tester);

      expect(find.text('Aarav & Meera'), findsWidgets);
      expect(find.text('Record a payment'), findsOneWidget);
      expect(find.byKey(const ValueKey('fully_paid_banner')), findsNothing);
      expect(
        find.byKey(const ValueKey('details_remaining_balance')),
        findsOneWidget,
      );
      // Advance payment appears in the history.
      final advance = harness.controller.findBooking(id)!.payments.single;
      expect(
        find.byKey(ValueKey('payment_history_${advance.id}')),
        findsOneWidget,
      );

      // Open the payment sheet and reject an overpayment.
      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('record_payment_button')),
      );
      await settleUi(tester);
      expect(find.text('Record a payment'), findsWidgets);

      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('payment_amount_field')),
        '999999',
      );
      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('payment_save_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Payment cannot be more than ₹40,000 remaining.'),
        findsOneWidget,
      );
      expect(harness.controller.findBooking(id)!.payments, hasLength(1));

      // Zero is rejected too.
      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('payment_amount_field')),
        '0',
      );
      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('payment_save_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a payment amount greater than zero.'),
        findsOneWidget,
      );

      // Record a valid partial payment with a note.
      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('payment_amount_field')),
        '25000',
      );
      await _enterVisibleText(
        tester,
        find.byKey(const ValueKey('payment_note_field')),
        'UPI transfer',
      );
      expect(
        find.text('Enter a payment amount greater than zero.'),
        findsNothing,
      );
      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('payment_save_button')),
      );
      await settleUi(tester);

      expect(find.text('Payment recorded. Balance updated.'), findsOneWidget);
      var booking = harness.controller.findBooking(id)!;
      expect(booking.totalPaid, 35000);
      expect(booking.remainingBalance, 15000);
      expect(booking.payments, hasLength(2));
      final recorded = booking.payments.firstWhere((p) => !p.isAdvance);
      expect(recorded.amount, 25000);
      expect(recorded.note, 'UPI transfer');
      expect(recorded.paidOn, harness.controller.today);
      expect(
        find.byKey(ValueKey('payment_history_${recorded.id}')),
        findsOneWidget,
      );
      expect(find.text('Record a payment'), findsOneWidget);

      // Pay the rest using the "Full balance" shortcut.
      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('record_payment_button')),
      );
      await settleUi(tester);
      await tester.tap(find.byKey(const ValueKey('payment_full_balance')));
      await tester.pumpAndSettle();
      final amountField = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey('payment_amount_field')),
          matching: find.byType(EditableText),
        ),
      );
      expect(amountField.controller.text, '15000');

      await _tapWhenVisible(
        tester,
        find.byKey(const ValueKey('payment_save_button')),
      );
      await settleUi(tester);

      booking = harness.controller.findBooking(id)!;
      expect(booking.totalPaid, 50000);
      expect(booking.remainingBalance, 0);
      expect(booking.statusOn(harness.controller.today), PaymentStatus.paid);
      expect(booking.payments, hasLength(3));
      expect(find.byKey(const ValueKey('fully_paid_banner')), findsOneWidget);
      expect(find.byKey(const ValueKey('record_payment_button')), findsNothing);
      expect(find.text('Record a payment'), findsNothing);
    });

    testWidgets('details screen shows an overdue note for past deadlines', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);
      final id = await harness.controller.addBooking(
        booking: makeBooking(
          clientName: 'Late Payer',
          totalPrice: 30000,
          eventDate: DateTime(2027, 1, 15),
          dueDate: DateTime(2026, 12, 20),
        ),
        advancePayment: 0,
      );

      await pumpTestApp(
        tester,
        harness,
        home: BookingDetailsScreen(bookingId: id),
      );
      await settleUi(tester);

      expect(find.text('Overdue'), findsWidgets);
      expect(find.textContaining('8 days'), findsWidgets);
      expect(find.textContaining('is still outstanding'), findsOneWidget);
      expect(find.text('₹30,000'), findsWidgets);
    });

    testWidgets('missing booking shows a friendly not-found state', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);

      await pumpTestApp(
        tester,
        harness,
        home: const BookingDetailsScreen(bookingId: 999),
      );
      await settleUi(tester);

      expect(find.text('Booking not found'), findsOneWidget);
      await tester.tap(find.text('Go back'));
      await settleUi(tester);
    });
  });
}
