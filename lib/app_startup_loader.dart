import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Controls the one persistent loader layered above the whole application.
class AppLoadingController {
  final ValueNotifier<bool> isVisible = ValueNotifier<bool>(true);

  void show() {
    if (!isVisible.value) isVisible.value = true;
  }

  void hide() {
    if (isVisible.value) isVisible.value = false;
  }

  void dispose() => isVisible.dispose();
}

/// Shared prismatic loader used by startup, cloud sync and page data loading.
class AppStartupLoader extends StatelessWidget {
  const AppStartupLoader({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Vazirmatn',
        scaffoldBackgroundColor: const Color(0xFFFFF8F3),
      ),
      home: Scaffold(
        backgroundColor: const Color(0xFFFFF8F3),
        body: SafeArea(child: Center(child: AppLoadingView(message: message))),
      ),
    );
  }
}

/// One reusable loader so all waiting states share the same animation and artwork.
class AppLoadingView extends StatefulWidget {
  const AppLoadingView({
    super.key,
    this.message,
    this.compact = false,
  });

  final String? message;
  final bool compact;

  @override
  State<AppLoadingView> createState() => _AppLoadingViewState();
}

class _AppLoadingViewState extends State<AppLoadingView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final imageWidth = widget.compact ? 170.0 : 230.0;
    final imageHeight = widget.compact ? 193.0 : 261.0;

    return Semantics(
      liveRegion: true,
      label: widget.message ?? 'بارگذاری برنامه',
      child: SizedBox(
        width: double.infinity,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.compact ? 230 : 340),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, child) {
                      final scale = reduceMotion ? 1.0 : 0.985 + (_pulse.value * 0.03);
                      return Transform.scale(scale: scale, child: child);
                    },
                    child: SizedBox(
                      width: imageWidth,
                      height: imageHeight,
                      child: SvgPicture.asset(
                        'assets/Prismatic Glass Loader (1).svg',
                        fit: BoxFit.contain,
                        semanticsLabel: 'DateTime',
                      ),
                    ),
                  ),
                  if (widget.message != null && widget.message!.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      widget.message!,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(
                        fontFamily: 'Vazirmatn',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF8A746A),
                        height: 1.7,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
