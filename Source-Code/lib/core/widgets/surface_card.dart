import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Soft, elevated white surface used across the app.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderRadius = 24,
    this.color,
    this.borderColor,
    this.onTap,
    this.gradient,
    this.boxShadow,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;
  final Gradient? gradient;
  final List<BoxShadow>? boxShadow;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final decoration = BoxDecoration(
      color: gradient == null ? (color ?? AppColors.surface) : null,
      gradient: gradient,
      borderRadius: radius,
      border: gradient == null
          ? Border.all(
              color: borderColor ?? AppColors.border.withValues(alpha: 0.9),
            )
          : null,
      boxShadow:
          boxShadow ??
          (gradient == null
              ? [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.045),
                    blurRadius: 26,
                    offset: const Offset(0, 10),
                  ),
                ]
              : null),
    );

    if (onTap == null) {
      return Container(decoration: decoration, padding: padding, child: child);
    }

    return DecoratedBox(
      decoration: decoration,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
