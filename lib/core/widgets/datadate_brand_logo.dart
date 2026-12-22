import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// A small, cached vector wordmark. Its entrance animation runs once and then
/// settles into a static frame; it never owns a repeating ticker.
class DatadateBrandLogo extends StatelessWidget {
  const DatadateBrandLogo({
    super.key,
    required this.width,
    required this.height,
    this.animate = true,
  });

  final double width;
  final double height;
  final bool animate;

  static const String assetPath =
      'assets/datadate_liquid_glass_optimized.svg';

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final image = RepaintBoundary(
      child: SvgPicture.asset(
        assetPath,
        width: width,
        height: height,
        fit: BoxFit.contain,
        semanticsLabel: 'DataDate',
      ),
    );

    if (!animate || reduceMotion) {
      return SizedBox(width: width, height: height, child: image);
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 820),
      curve: Curves.easeOutBack,
      child: image,
      builder: (context, progress, child) {
        final visible = progress.clamp(0.0, 1.0).toDouble();
        final scale = 0.88 + (progress * 0.12);
        return SizedBox(
          width: width,
          height: height,
          child: Opacity(
            opacity: visible,
            child: Transform.translate(
              offset: Offset(0, (1 - visible) * 4),
              child: Transform.scale(
                scale: scale,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
