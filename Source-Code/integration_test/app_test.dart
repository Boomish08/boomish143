import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notifyloop/data/repositories/app_database.dart';
import 'package:notifyloop/main.dart' as app;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// End-to-end device test for Notifyloop.
///
/// Runs the real app entry point against on-device SQLite and manually drives
/// every core flow through the UI: onboarding, creating bookings with the
/// form's date pickers, dashboard totals, search and filters, recording
/// partial and final payments, editing, calendar agenda and deletion.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'manual booking, payment, edit, search, calendar and delete flow',
    (tester) async {
      // Start from a clean install state so onboarding is shown.
      final dbDirectory = await getDatabasesPath();
      await deleteDatabase(p.join(dbDirectory, AppDatabase.databaseName));

      app.main();
      await waitFor(tester, find.byKey(const ValueKey('onboarding_skip')));

      // ---- Onboarding -----------------------------------------------------
      await tapAndSettle(tester, find.byKey(const ValueKey('onboarding_skip')));
      await waitFor(tester, find.byKey(const ValueKey('new_booking_fab_0')));

      // ---- Dashboard empty state ------------------------------------------
      expect(
        find.textContaining('Add your first booking').hitTestable(),
        findsWidgets,
      );

      // ---- Create the first booking through the form ----------------------
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('new_booking_fab_0')),
      );
      await waitFor(tester, find.byKey(const ValueKey('booking_client_field')));

      await enterText(
        tester,
        const ValueKey('booking_client_field'),
        'Integration Wedding',
      );
      await enterText(
        tester,
        const ValueKey('booking_phone_field'),
        '+91 98765 43210',
      );
      await enterText(
        tester,
        const ValueKey('booking_title_field'),
        'Sangeet Night',
      );

      // Exercise both date pickers (accept today's date).
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('booking_event_date_field')),
      );
      await waitFor(tester, find.text('OK'));
      await tapAndSettle(tester, find.text('OK'));
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('booking_due_date_field')),
      );
      await waitFor(tester, find.text('OK'));
      await tapAndSettle(tester, find.text('OK'));

      await enterText(
        tester,
        const ValueKey('booking_total_field'),
        '120000',
      );
      await enterText(
        tester,
        const ValueKey('booking_advance_field'),
        '30000',
      );
      await enterText(
        tester,
        const ValueKey('booking_notes_field'),
        'Manual entry from the Android device test.',
      );
      await hideKeyboard(tester);

      // Live preview reflects total, advance and balance before saving.
      expect(find.text('₹90,000').hitTestable(), findsWidgets);

      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('booking_save_button')),
      );
      await waitFor(tester, find.text('Booking created successfully.'));
      await waitFor(tester, find.text('₹90,000').hitTestable());

      // Dashboard reflects the new booking's outstanding balance.
      expect(
        find.textContaining('Add your first booking').hitTestable(),
        findsNothing,
      );

      // ---- Create a second booking (birthday, fully paid) -----------------
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('new_booking_fab_0')),
      );
      await waitFor(tester, find.byKey(const ValueKey('booking_client_field')));
      await enterText(
        tester,
        const ValueKey('booking_client_field'),
        'Riya Turns Five',
      );
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('category_birthday')),
      );
      await enterText(tester, const ValueKey('booking_total_field'), '20000');
      await enterText(
        tester,
        const ValueKey('booking_advance_field'),
        '20000',
      );
      await hideKeyboard(tester);
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('booking_save_button')),
      );
      await waitFor(tester, find.text('Booking created successfully.'));

      // ---- Bookings tab: cards, search, filter ----------------------------
      await tapAndSettle(tester, navDestination('Bookings'));
      final cards = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'booking_card_',
            ),
      );
      await waitFor(tester, cards);
      expect(cards.hitTestable(), findsNWidgets(2));
      expect(find.text('Riya Turns Five').hitTestable(), findsOneWidget);
      expect(find.text('Fully settled').hitTestable(), findsOneWidget);
      expect(find.text('₹90,000 due').hitTestable(), findsOneWidget);

      // Search narrows the list.
      await enterText(tester, const ValueKey('bookings_search'), 'riya');
      await pumpBriefly(tester);
      expect(cards.hitTestable(), findsOneWidget);
      expect(find.text('Riya Turns Five').hitTestable(), findsOneWidget);
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('bookings_search_clear')),
      );
      await pumpBriefly(tester);
      expect(cards.hitTestable(), findsNWidgets(2));

      // Status filter keeps only the partially paid booking.
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('bookings_filter_button')),
      );
      await waitFor(
        tester,
        find.byKey(const ValueKey('filter_status_partiallyPaid')),
      );
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('filter_status_partiallyPaid')),
      );
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('filter_apply_button')),
      );
      await pumpBriefly(tester);
      expect(cards.hitTestable(), findsOneWidget);
      expect(find.text('Integration Wedding').hitTestable(), findsOneWidget);

      // Clear the active filter.
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('clear_all_filters')),
      );
      await pumpBriefly(tester);
      expect(cards.hitTestable(), findsNWidgets(2));

      // ---- Booking details and payments -----------------------------------
      await tapAndSettle(
        tester,
        find.text('Integration Wedding').hitTestable(),
      );
      await waitFor(
        tester,
        find.byKey(const ValueKey('details_remaining_balance')),
      );
      expect(find.text('Partially Paid').hitTestable(), findsWidgets);
      expect(find.text('₹90,000').hitTestable(), findsWidgets);

      // Partial payment of ₹40,000 leaves ₹50,000 outstanding.
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('record_payment_button')),
      );
      await waitFor(
        tester,
        find.byKey(const ValueKey('payment_amount_field')),
      );
      await enterText(
        tester,
        const ValueKey('payment_amount_field'),
        '40000',
      );
      await enterText(
        tester,
        const ValueKey('payment_note_field'),
        'Bank transfer',
      );
      await hideKeyboard(tester);
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('payment_save_button')),
      );
      await waitFor(tester, find.text('Payment recorded. Balance updated.'));
      await waitFor(tester, find.text('₹50,000').hitTestable());

      // Full balance shortcut settles the booking.
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('record_payment_button')),
      );
      await waitFor(tester, find.byKey(const ValueKey('payment_full_balance')));
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('payment_full_balance')),
      );
      await hideKeyboard(tester);
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('payment_save_button')),
      );
      await waitFor(tester, find.byKey(const ValueKey('fully_paid_banner')));
      expect(
        find.byKey(const ValueKey('record_payment_button')).hitTestable(),
        findsNothing,
      );

      // ---- Edit booking ----------------------------------------------------
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('details_edit_button')),
      );
      await waitFor(tester, find.byKey(const ValueKey('booking_client_field')));
      await enterText(tester, const ValueKey('booking_total_field'), '130000');
      await hideKeyboard(tester);
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('booking_save_button')),
      );
      await waitFor(tester, find.text('Booking updated.'));
      // Total rose to ₹1,30,000 with ₹1,20,000 paid, so ₹10,000 is still due.
      await waitFor(tester, find.text('₹10,000').hitTestable());

      // ---- Calendar tab ----------------------------------------------------
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('details_back_button')),
      );
      await tapAndSettle(tester, navDestination('Calendar'));
      final now = DateTime.now();
      final todayCell = find.byKey(
        ValueKey('calendar_day_${now.year}_${now.month}_${now.day}'),
      );
      await waitFor(tester, todayCell);
      await tapAndSettle(tester, todayCell);
      await waitFor(tester, find.byKey(const ValueKey('agenda_event_1')));
      expect(find.text('Integration Wedding').hitTestable(), findsWidgets);
      // The edited ₹10,000 remaining balance produces a deadline item too.
      expect(
        find.byKey(const ValueKey('agenda_deadline_1')).hitTestable(),
        findsOneWidget,
      );

      // Opening an event from the agenda shows its details.
      await tapAndSettle(tester, find.byKey(const ValueKey('agenda_event_1')));
      await waitFor(
        tester,
        find.byKey(const ValueKey('details_remaining_balance')),
      );
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('details_back_button')),
      );

      // ---- Delete the second booking from its details ----------------------
      await tapAndSettle(tester, navDestination('Bookings'));
      await pumpBriefly(tester);
      await tapAndSettle(tester, find.text('Riya Turns Five').hitTestable());
      await waitFor(tester, find.byKey(const ValueKey('details_delete_button')));
      await tapAndSettle(
        tester,
        find.byKey(const ValueKey('details_delete_button')),
      );
      await waitFor(tester, find.text('Delete this booking?'));
      await tapAndSettle(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete booking'),
        ),
      );
      await waitFor(tester, find.text('Booking deleted.'));
      await pumpBriefly(tester);
      expect(cards.hitTestable(), findsOneWidget);
      expect(find.text('Integration Wedding').hitTestable(), findsOneWidget);

      // ---- Settings tab ----------------------------------------------------
      await tapAndSettle(tester, navDestination('Settings'));
      await waitFor(
        tester,
        find.byKey(const ValueKey('notification_status_title')),
      );

      // ---- Back home: the ledger still shows the remaining balance --------
      await tapAndSettle(tester, navDestination('Home'));
      await pumpBriefly(tester);
      expect(find.text('₹10,000').hitTestable(), findsWidgets);
    },
  );
}

Finder navDestination(String label) {
  return find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );
}

Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }
  throw TestFailure('Timed out waiting for $finder');
}

Future<void> pumpBriefly(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await waitFor(tester, finder);
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 150));
  await tester.tap(finder.first);
  await pumpBriefly(tester);
}

Future<void> enterText(
  WidgetTester tester,
  ValueKey<String> key,
  String text,
) async {
  final finder = find.byKey(key);
  await waitFor(tester, finder);
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 150));
  await tester.tap(finder);
  await tester.pump(const Duration(milliseconds: 150));
  await tester.enterText(finder, text);
  await tester.pump(const Duration(milliseconds: 150));
}

Future<void> hideKeyboard(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump(const Duration(milliseconds: 250));
}
