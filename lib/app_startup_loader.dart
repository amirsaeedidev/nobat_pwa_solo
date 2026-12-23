import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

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

/// Shared startup loader using the looping Prismatic Glass Lottie animation.
class AppStartupLoader extends StatelessWidget {
  const AppStartupLoader({super.key, this.message});

  final String? message;

  static const Color background = Color(0xFF261D38);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Vazirmatn',
        scaffoldBackgroundColor: background,
      ),
      home: Scaffold(
        backgroundColor: background,
        body: SafeArea(child: Center(child: AppLoadingView(message: message))),
      ),
    );
  }
}

/// Lightweight centered startup animation loops until app initialization completes.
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

class _AppLoadingViewState extends State<AppLoadingView> {
  static const Color _messageColor = Color(0xFFE4DDEC);

  @override
  Widget build(BuildContext context) {
    final imageWidth = widget.compact ? 220.0 : 256.0;
    final imageHeight = widget.compact ? 250.0 : 290.0;

    return Semantics(
      liveRegion: true,
      label: widget.message ?? 'بارگذاری برنامه',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewportHeight = constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : 0.0;

          return SizedBox(
            width: double.infinity,
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: viewportHeight),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 18,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        RepaintBoundary(
                          child: Lottie.asset(
                            'assets/prismatic_glass_loader_v2.json',
                            width: imageWidth,
                            height: imageHeight,
                            fit: BoxFit.contain,
                            repeat: true,
                            errorBuilder: (context, error, stackTrace) {
                              debugPrint(
                                '[DateTime][Loader] Lottie failed; '
                                'showing safe fallback: $error',
                              );
                              return SizedBox(
                                width: imageWidth,
                                height: imageHeight,
                                child: Center(
                                  child: SizedBox(
                                    width: 42,
                                    height: 42,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      valueColor:
                                          const AlwaysStoppedAnimation<Color>(
                                        Color(0xFFE9D9FF),
                                      ),
                                      backgroundColor:
                                          const Color(0x334D3A68),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        if (widget.message != null &&
                            widget.message!.trim().isNotEmpty) ...[
                          const SizedBox(height: 22),
                          Text(
                            widget.message!,
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.rtl,
                            style: const TextStyle(
                              fontFamily: 'Vazirmatn',
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                              color: _messageColor,
                              height: 1.8,
                              decoration: TextDecoration.none,
                              decorationColor: Colors.transparent,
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
        },
      ),
    );
  }
}
