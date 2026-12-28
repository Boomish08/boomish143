import 'package:material_ui/material_ui.dart';

/// Notifyloop brand palette: deep navy, vivid purple, clean white and soft pink.
class AppColors {
  AppColors._();

  static const Color navy = Color(0xFF0B1B3F);
  static const Color navyDeep = Color(0xFF07132D);
  static const Color navySoft = Color(0xFF1B2C57);

  static const Color purple = Color(0xFF6247F5);
  static const Color purpleDeep = Color(0xFF4B32D9);
  static const Color purpleLight = Color(0xFF8B72FF);
  static const Color purpleSoft = Color(0xFFEEEAFE);
  static const Color lavender = Color(0xFFD9D1FF);

  static const Color pink = Color(0xFFF472B6);
  static const Color pinkBright = Color(0xFFFF8BC2);
  static const Color pinkDeep = Color(0xFFE0448F);
  static const Color pinkSoft = Color(0xFFFDEBF4);

  static const Color background = Color(0xFFF5F6FB);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF0F2F9);
  static const Color border = Color(0xFFE6E9F2);
  static const Color borderStrong = Color(0xFFD5DAE8);

  static const Color ink = Color(0xFF0B1B3F);
  static const Color inkMuted = Color(0xFF66708A);
  static const Color inkFaint = Color(0xFF98A1B8);

  static const Color success = Color(0xFF0E9F6E);
  static const Color successSoft = Color(0xFFE5F8F0);
  static const Color warning = Color(0xFFD97706);
  static const Color warningSoft = Color(0xFFFFF3DF);
  static const Color danger = Color(0xFFE5484D);
  static const Color dangerSoft = Color(0xFFFFECEC);

  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy, Color(0xFF33249C), purple],
    stops: [0.0, 0.52, 1.0],
  );

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0B1B3F), Color(0xFF2B2185), Color(0xFF6247F5)],
    stops: [0.0, 0.55, 1.0],
  );

  static const LinearGradient purplePinkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [purple, Color(0xFF8A5CF6), pink],
  );

  static const LinearGradient pinkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF472B6), Color(0xFFFF9BCB)],
  );
}
