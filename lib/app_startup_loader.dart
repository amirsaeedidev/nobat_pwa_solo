import 'package:flutter/material.dart';

import 'core/widgets/datadate_brand_logo.dart';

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

/// Shared startup loader with a transparent, lightweight brand SVG.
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

/// Lightweight loader: the logo enters once, then stays still while data loads.
class AppLoadingView extends StatelessWidget {
  const AppLoadingView({
    super.key,
    this.message,
    this.compact = false,
  });

  static const Color _messageColor = Color(0xFFE4DDEC);

  final String? message;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final imageWidth = compact ? 170.0 : 258.0;
    final imageHeight = imageWidth / 3;

    return Semantics(
      liveRegion: true,
      label: message ?? 'بارگذاری برنامه',
      child: SizedBox(
        width: double.infinity,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: compact ? 230 : 340),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DatadateBrandLogo(
                    width: imageWidth,
                    height: imageHeight,
                  ),
                  if (message != null && message!.trim().isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      message!,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(
                        fontFamily: 'Vazirmatn',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: _messageColor,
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
