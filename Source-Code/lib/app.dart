import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'features/splash/splash_screen.dart';
import 'state/app_controller.dart';
import 'state/app_scope.dart';

class NotifyloopApp extends StatelessWidget {
  const NotifyloopApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: controller,
      child: MaterialApp(
        title: 'Notifyloop',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        themeMode: ThemeMode.light,
        home: const SplashScreen(),
      ),
    );
  }
}
