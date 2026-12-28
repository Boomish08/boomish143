import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notifyloop/core/theme/app_theme.dart';
import 'package:notifyloop/state/app_scope.dart';

import 'test_harness.dart';

/// Pumps a widget wrapped in the production theme and [AppScope].
Future<void> pumpTestApp(
  WidgetTester tester,
  TestHarness harness, {
  required Widget home,
}) async {
  await tester.pumpWidget(
    AppScope(
      controller: harness.controller,
      child: MaterialApp(
        title: 'Notifyloop',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        themeMode: ThemeMode.light,
        home: home,
      ),
    ),
  );
  await tester.pump();
}

/// Advances past staggered [FadeSlideIn] delays and settles every animation.
Future<void> settleUi(
  WidgetTester tester, {
  Duration advance = const Duration(milliseconds: 900),
}) async {
  await tester.pump(advance);
  await tester.pumpAndSettle();
}

/// Scrolls the first vertical [Scrollable] until [finder] is visible.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    240,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}
