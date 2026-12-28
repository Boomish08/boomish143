import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notifyloop/data/models/booking_category.dart';
import 'package:notifyloop/features/bookings/booking_details_screen.dart';
import 'package:notifyloop/features/calendar/calendar_screen.dart';
import 'package:notifyloop/features/shell/main_shell.dart';

import '../support/pump.dart';
import '../support/test_harness.dart';

Future<void> _tapWhenVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

/// Seeds three bookings across December 2026 and January 2027:
/// - id 1: wedding, event 31 Dec, deadline 5 Jan, partially paid.
/// - id 2: corporate, event 20 Jan, deadline 20 Dec, unpaid/overdue.
/// - id 3: birthday, event 10 Dec, deadline 15 Dec, fully paid.
Future<void> _seed(TestHarness harness) async {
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
      totalPrice: 20000,
      eventDate: DateTime(2026, 12, 10),
      dueDate: DateTime(2026, 12, 15),
    ),
    advancePayment: 20000,
  );
}

void main() {
  testWidgets('month grid marks events and deadlines with a day agenda', (
    tester,
  ) async {
    final harness = await TestHarness.create();
    addTearDown(harness.dispose);
    await _seed(harness);
    final opened = <int>[];

    await pumpTestApp(
      tester,
      harness,
      home: Scaffold(body: CalendarScreen(onOpenBooking: opened.add)),
    );
    await settleUi(tester);

    // December 2026: two events, one open deadline (paid bookings excluded).
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('2 events • 1 payment deadline'), findsOneWidget);
    expect(find.byKey(const ValueKey('calendar_grid_2026_12')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('calendar_day_2026_12_31')),
      findsOneWidget,
    );

    // Today starts selected with nothing on the agenda.
    final agendaTitle = find.byKey(const ValueKey('calendar_agenda_title'));
    expect(tester.widget<Text>(agendaTitle).data, 'Today');
    expect(find.text('Nothing scheduled'), findsOneWidget);

    // Select the event day.
    await _tapWhenVisible(
      tester,
      find.byKey(const ValueKey('calendar_day_2026_12_31')),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(agendaTitle).data, 'Thu, 31 Dec 2026');
    expect(find.text('Events • 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('agenda_event_1')), findsOneWidget);
    expect(find.byKey(const ValueKey('agenda_deadline_1')), findsNothing);
    expect(find.text('Aarav & Meera'), findsOneWidget);

    // Select the deadline day for the corporate booking.
    await _tapWhenVisible(
      tester,
      find.byKey(const ValueKey('calendar_day_2026_12_20')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Payment deadlines • 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('agenda_deadline_2')), findsOneWidget);
    expect(find.byKey(const ValueKey('agenda_event_2')), findsNothing);

    await _tapWhenVisible(
      tester,
      find.byKey(const ValueKey('agenda_deadline_2')),
    );
    await tester.pumpAndSettle();
    expect(opened, [2]);

    // A paid booking's deadline day is not marked as an open deadline.
    await _tapWhenVisible(
      tester,
      find.byKey(const ValueKey('calendar_day_2026_12_15')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nothing scheduled'), findsOneWidget);

    // The paid booking's event day still shows its event.
    await _tapWhenVisible(
      tester,
      find.byKey(const ValueKey('calendar_day_2026_12_10')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda_event_3')), findsOneWidget);
    expect(find.text('Riya Turns Five'), findsOneWidget);

    // Next month: January 2027 has the corporate event and the wedding deadline.
    await _tapWhenVisible(tester, find.byKey(const ValueKey('calendar_next')));
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.text('1 event • 1 payment deadline'), findsOneWidget);
    expect(find.byKey(const ValueKey('calendar_grid_2027_1')), findsOneWidget);

    await _tapWhenVisible(
      tester,
      find.byKey(const ValueKey('calendar_day_2027_1_5')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda_deadline_1')), findsOneWidget);
    await _tapWhenVisible(
      tester,
      find.byKey(const ValueKey('agenda_deadline_1')),
    );
    await tester.pumpAndSettle();
    expect(opened, [2, 1]);

    await _tapWhenVisible(
      tester,
      find.byKey(const ValueKey('calendar_day_2027_1_20')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda_event_2')), findsOneWidget);
    await _tapWhenVisible(tester, find.byKey(const ValueKey('agenda_event_2')));
    await tester.pumpAndSettle();
    expect(opened, [2, 1, 2]);

    // February is empty.
    await _tapWhenVisible(tester, find.byKey(const ValueKey('calendar_next')));
    await tester.pumpAndSettle();
    expect(find.text('February 2027'), findsOneWidget);
    expect(find.text('Nothing scheduled this month'), findsOneWidget);

    // Previous month and Today both navigate back to December 2026 / today.
    await _tapWhenVisible(tester, find.byKey(const ValueKey('calendar_prev')));
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);

    await _tapWhenVisible(tester, find.byKey(const ValueKey('calendar_today')));
    await tester.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);
    expect(tester.widget<Text>(agendaTitle).data, 'Today');
    expect(find.text('Nothing scheduled'), findsOneWidget);
  });

  testWidgets('tapping a calendar event inside the shell opens its details', (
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

    await pumpTestApp(tester, harness, home: const MainShell());
    await settleUi(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Calendar'),
      ),
    );
    await settleUi(tester);

    await _tapWhenVisible(
      tester,
      find.byKey(const ValueKey('calendar_day_2026_12_31')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('agenda_event_1')), findsOneWidget);

    await _tapWhenVisible(tester, find.byKey(const ValueKey('agenda_event_1')));
    await settleUi(tester);

    expect(find.byType(BookingDetailsScreen), findsOneWidget);
    expect(find.text('Booking details'), findsOneWidget);
    expect(find.text('Aarav & Meera'), findsWidgets);
  });

  testWidgets('calendar shows a clean empty month and today agenda', (
    tester,
  ) async {
    final harness = await TestHarness.create();
    addTearDown(harness.dispose);

    await pumpTestApp(
      tester,
      harness,
      home: Scaffold(body: CalendarScreen(onOpenBooking: (_) {})),
    );
    await settleUi(tester);

    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('Nothing scheduled this month'), findsOneWidget);
    expect(find.text('Nothing scheduled'), findsOneWidget);
    expect(find.text('Events • 1'), findsNothing);
    expect(find.text('Payment deadlines • 1'), findsNothing);
  });
}
