import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Lightweight brand mark with a subtle, continuously repeating motion.
class DatadateBrandLogo extends StatefulWidget {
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
  State<DatadateBrandLogo> createState() => _DatadateBrandLogoState();
}

class _DatadateBrandLogoState extends State<DatadateBrandLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    if (widget.animate) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant DatadateBrandLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0.5;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final image = RepaintBoundary(
      child: SvgPicture.asset(
        widget.assetPath,
        width: widget.width,
        height: widget.height,
        fit: BoxFit.contain,
        semanticsLabel: 'DataDate',
      ),
    );

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: widget.animate && !reduceMotion
          ? AnimatedBuilder(
              animation: _controller,
              child: image,
              builder: (context, child) {
                final pulse = Curves.easeInOut.transform(_controller.value);
                final scale = 0.985 + (pulse * 0.03);
                final lift = (pulse - 0.5) * 1.8;
                return Transform.translate(
                  offset: Offset(0, lift),
                  child: Transform.scale(scale: scale, child: child),
                );
              },
            )
          : image,
    );
  }
}
