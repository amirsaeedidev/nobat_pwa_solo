import 'package:flutter/material.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import '../../../../app/theme/app_palette.dart';

/// Shared transparency policy for every Liquid Glass surface on the dashboard.
/// Avoids the dark regular-material wash in light and pastel themes.
class DashboardGlassStyle {
  const DashboardGlassStyle._();

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// Use the package's stable public constructor rather than unavailable
  /// ios27Clear presets (not exposed by the pinned dev.2 dependency).
  static LiquidGlassSettings settings(BuildContext context) =>
      const LiquidGlassSettings(
        refractionHeight: 30,
        refractionAmount: 80,
        refractionFitsShape: true,
        backdropShrink: 0.1,
        frost: 20,
        dispersion: 0.9,
        highlight: 0,
        contourStrength: 0.1,
        contourDirectionality: 0.1,
        bevelShadowStrength: 0.1,
        tintAmount: 0,
      );

  static LiquidGlassAppearance appearance(BuildContext context) =>
      LiquidGlassAppearance(
        tint: isDark(context)
            ? const Color(0x16000000)
            : const Color(0x00000000),
      );

  static Color surface(BuildContext context, {double darkAlpha = 0.06}) {
    if (!isDark(context)) return Colors.transparent;
    return context.pal.surface.withValues(alpha: darkAlpha);
  }

  static double borderAlpha(BuildContext context) => isDark(context) ? 0.20 : 0.12;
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
