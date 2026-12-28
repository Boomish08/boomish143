import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// The Notifyloop brand mark: a ringing bell with a soft-pink notification dot.
class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.size = 52,
    this.showShadow = true,
    this.borderRadius,
  });

  final double size;
  final bool showShadow;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? size * 0.29;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, Color(0xFF33249C), AppColors.purple],
          stops: [0.0, 0.5, 1.0],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.2),
          width: math.max(1, size * 0.018),
        ),
        boxShadow: showShadow
            ? [
                BoxShadow(
                  color: AppColors.purple.withValues(alpha: 0.30),
                  blurRadius: size * 0.42,
                  offset: Offset(0, size * 0.16),
                ),
                BoxShadow(
                  color: AppColors.pink.withValues(alpha: 0.16),
                  blurRadius: size * 0.5,
                  offset: Offset(0, size * 0.1),
                ),
              ]
            : null,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Center(
            child: Icon(
              Icons.notifications_active_rounded,
              color: Colors.white,
              size: size * 0.56,
            ),
          ),
          Positioned(
            right: size * 0.15,
            top: size * 0.15,
            child: Container(
              width: size * 0.2,
              height: size * 0.2,
              decoration: BoxDecoration(
                color: AppColors.pink,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white,
                  width: math.max(1.4, size * 0.038),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Wordmark used on the splash screen and in app information cards.
class AppWordmark extends StatelessWidget {
  const AppWordmark({
    super.key,
    this.onDark = false,
    this.fontSize = 34,
    this.subtitle,
    this.textAlign = TextAlign.start,
  });

  final bool onDark;
  final double fontSize;
  final String? subtitle;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: textAlign == TextAlign.center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Notify',
                style: TextStyle(
                  color: onDark ? Colors.white : AppColors.navy,
                  fontWeight: FontWeight.w800,
                  fontSize: fontSize,
                  letterSpacing: -1.0,
                  height: 1.1,
                ),
              ),
              TextSpan(
                text: 'loop',
                style: TextStyle(
                  color: onDark ? AppColors.pinkBright : AppColors.purple,
                  fontWeight: FontWeight.w800,
                  fontSize: fontSize,
                  letterSpacing: -1.0,
                  height: 1.1,
                ),
              ),
            ],
          ),
          textAlign: textAlign,
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            textAlign: textAlign,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: onDark
                  ? Colors.white.withValues(alpha: 0.72)
                  : AppColors.inkMuted,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ],
    );
  }
}
