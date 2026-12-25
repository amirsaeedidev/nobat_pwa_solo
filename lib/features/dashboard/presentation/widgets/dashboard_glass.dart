import 'package:flutter/material.dart';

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
