import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notifyloop/core/widgets/app_logo.dart';
import 'package:notifyloop/features/onboarding/onboarding_screen.dart';
import 'package:notifyloop/features/settings/settings_screen.dart';
import 'package:notifyloop/features/shell/main_shell.dart';
import 'package:notifyloop/features/splash/splash_screen.dart';

import '../support/pump.dart';
import '../support/test_harness.dart';

void main() {
  group('Splash screen', () {
    testWidgets('initializes storage and opens onboarding on first launch', (
      tester,
    ) async {
      final harness = await TestHarness.create(initialize: false);
      addTearDown(harness.dispose);

      await pumpTestApp(
        tester,
        harness,
        home: const SplashScreen(minimumDuration: Duration(milliseconds: 20)),
      );

      expect(find.byType(AppLogo), findsOneWidget);
      expect(find.byType(AppWordmark), findsOneWidget);
      expect(find.text('Preparing your workspace'), findsOneWidget);

      // Let the minimum splash delay and the fade route both complete.
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(harness.controller.initialized, isTrue);
      final db = await harness.database.database;
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'bookings'",
      );
      expect(tables, hasLength(1));
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(
        find.text('Every booking, beautifully in one place.'),
        findsOneWidget,
      );
      expect(find.text('Skip'), findsOneWidget);
    });

    testWidgets('skips onboarding for returning users', (tester) async {
      final harness = await TestHarness.create(initialize: false);
      addTearDown(harness.dispose);
      await harness.repository.writeSettings({'onboarding_complete': '1'});

      await pumpTestApp(
        tester,
        harness,
        home: const SplashScreen(minimumDuration: Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pump(const Duration(milliseconds: 600));
      await settleUi(tester);

      expect(find.byType(MainShell), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.text('Good morning'), findsOneWidget);
    });

    testWidgets('shows a retry panel when local storage cannot be opened', (
      tester,
    ) async {
      final harness = await TestHarness.create(
        initialize: false,
        failToOpen: true,
      );
      addTearDown(harness.dispose);

      await pumpTestApp(
        tester,
        harness,
        home: const SplashScreen(minimumDuration: Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text("We couldn't open your workspace"), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(harness.controller.initialized, isFalse);

      // Retrying with the database still unavailable keeps the error state.
      await tester.tap(find.text('Try again'));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text("We couldn't open your workspace"), findsOneWidget);
    });
  });

  group('Onboarding', () {
    testWidgets('Skip completes onboarding and opens the main shell', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);

      await pumpTestApp(tester, harness, home: const OnboardingScreen());
      await settleUi(tester);

      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_back')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('onboarding_skip')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await settleUi(tester);

      expect(find.byType(MainShell), findsOneWidget);
      expect(harness.controller.onboardingComplete, isTrue);
      final settings = await harness.repository.readSettings();
      expect(settings['onboarding_complete'], '1');
    });

    testWidgets('walks through three pages and finishes with Get Started', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);

      await pumpTestApp(tester, harness, home: const OnboardingScreen());
      await settleUi(tester);

      // Page 1 -> 2.
      await tester.tap(find.byKey(const ValueKey('onboarding_primary')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text("Know what's paid and what's due."), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding_back')), findsOneWidget);

      // Back to page 1, then forward twice to page 3.
      await tester.tap(find.byKey(const ValueKey('onboarding_back')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(
        find.text('Every booking, beautifully in one place.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('onboarding_primary')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('onboarding_primary')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(
        find.text('Never miss a celebration or a due date.'),
        findsOneWidget,
      );
      expect(find.text('Get Started'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('onboarding_primary')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await settleUi(tester);

      expect(find.byType(MainShell), findsOneWidget);
      expect(harness.controller.onboardingComplete, isTrue);
    });
  });

  group('Main shell', () {
    testWidgets('bottom navigation switches between all four tabs', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);

      await pumpTestApp(tester, harness, home: const MainShell());
      await settleUi(tester);

      // Home tab.
      expect(find.text('Good morning'), findsOneWidget);
      expect(find.byKey(const ValueKey('new_booking_fab_0')), findsOneWidget);

      // Bookings tab.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Bookings'),
        ),
      );
      await settleUi(tester);
      expect(find.text('No bookings yet'), findsOneWidget);
      expect(find.byKey(const ValueKey('new_booking_fab_1')), findsOneWidget);

      // Calendar tab: no FAB.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Calendar'),
        ),
      );
      await settleUi(tester);
      expect(find.byKey(const ValueKey('calendar_today')), findsOneWidget);
      expect(find.byKey(const ValueKey('new_booking_fab_2')), findsNothing);
      expect(find.byKey(const ValueKey('fab_hidden')), findsOneWidget);

      // Settings tab: no FAB.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Settings'),
        ),
      );
      await settleUi(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Reminders'), findsOneWidget);
      expect(find.byKey(const ValueKey('fab_hidden')), findsOneWidget);

      // Back to Home.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Home'),
        ),
      );
      await settleUi(tester);
      expect(find.text('Good morning'), findsOneWidget);
    });

    testWidgets('home FAB opens the new booking form and back closes it', (
      tester,
    ) async {
      final harness = await TestHarness.create();
      addTearDown(harness.dispose);

      await pumpTestApp(tester, harness, home: const MainShell());
      await settleUi(tester);

      await tester.tap(find.byKey(const ValueKey('new_booking_fab_0')));
      await settleUi(tester);
      expect(find.text('New booking'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('booking_client_field')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('booking_form_back')));
      await settleUi(tester);
      expect(find.byKey(const ValueKey('booking_client_field')), findsNothing);
      expect(find.byType(MainShell), findsOneWidget);
    });
  });
}
