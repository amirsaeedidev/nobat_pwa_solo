import 'package:flutter/material.dart';
import '../../../../app/theme/app_palette.dart';

/// Shared transparency policy for every Liquid Glass surface on the dashboard.
/// Light themes stay completely untinted; dark themes use only a subtle surface tint.
class DashboardGlassStyle {
  const DashboardGlassStyle._();

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static double tintAmount(BuildContext context) => isDark(context) ? 0.10 : 0.0;

  static Color surface(BuildContext context, {double darkAlpha = 0.12}) {
    if (!isDark(context)) return Colors.transparent;
    return context.pal.surface.withValues(alpha: darkAlpha);
  }

  static double borderAlpha(BuildContext context) => isDark(context) ? 0.28 : 0.22;
}

/// Clips dashboard glass surfaces with a continuous corner profile that
/// matches LiquidRoundedSuperellipse instead of a standard rounded rectangle.
class DashboardGlassClip extends StatelessWidget {
  const DashboardGlassClip({
    super.key,
    required this.child,
    required this.radius,
  });

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: ShapeBorderClipper(
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
