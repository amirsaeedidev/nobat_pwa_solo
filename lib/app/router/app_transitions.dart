import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Lightweight transition used by regular Material routes.
/// Translation and opacity are kept on the compositor; no animated blur,
/// shadows or clipping are introduced here.
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return HeroMode(enabled: false, child: child);
    }

    final direction = Directionality.of(context);
    final primary = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final secondary = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    return SlideTransition(
      textDirection: direction,
      position: secondary.drive(
        Tween<Offset>(begin: Offset.zero, end: const Offset(0.018, 0)),
      ),
      child: SlideTransition(
        textDirection: direction,
        position: primary.drive(
          Tween<Offset>(begin: const Offset(-0.045, 0), end: Offset.zero),
        ),
        child: FadeTransition(opacity: primary, child: child),
      ),
    );
  }
}

/// Shared-axis motion for forms, subtle hierarchy motion for details,
/// and modal-like styles for full-screen flows when needed.
enum AppTransitionStyle { hierarchy, sharedAxis, bottomSheet, fadeScale }

CustomTransitionPage<T> appTransitionPage<T>({
  required LocalKey key,
  required Widget child,
  AppTransitionStyle style = AppTransitionStyle.hierarchy,
}) {
  final duration = switch (style) {
    AppTransitionStyle.hierarchy => const Duration(milliseconds: 270),
    AppTransitionStyle.sharedAxis => const Duration(milliseconds: 260),
    AppTransitionStyle.bottomSheet => const Duration(milliseconds: 300),
    AppTransitionStyle.fadeScale => const Duration(milliseconds: 230),
  };
  final reverseDuration = switch (style) {
    AppTransitionStyle.hierarchy => const Duration(milliseconds: 220),
    AppTransitionStyle.sharedAxis => const Duration(milliseconds: 210),
    AppTransitionStyle.bottomSheet => const Duration(milliseconds: 250),
    AppTransitionStyle.fadeScale => const Duration(milliseconds: 190),
  };

  return CustomTransitionPage<T>(
    key: key,
    child: child,
    transitionDuration: duration,
    reverseTransitionDuration: reverseDuration,
    opaque: true,
    barrierDismissible: false,
    transitionsBuilder: (context, animation, secondaryAnimation, pageChild) {
      if (MediaQuery.disableAnimationsOf(context)) {
        return HeroMode(enabled: false, child: pageChild);
      }

      final direction = Directionality.of(context);
      final curve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final outgoingCurve = CurvedAnimation(
        parent: secondaryAnimation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );

      late final Widget incoming;
      switch (style) {
        case AppTransitionStyle.sharedAxis:
          incoming = SlideTransition(
            textDirection: direction,
            position: curve.drive(
              Tween<Offset>(begin: const Offset(-0.075, 0), end: Offset.zero),
            ),
            child: FadeTransition(opacity: curve, child: pageChild),
          );
        case AppTransitionStyle.bottomSheet:
          incoming = SlideTransition(
            position: curve.drive(
              Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero),
            ),
            child: FadeTransition(opacity: curve, child: pageChild),
          );
        case AppTransitionStyle.fadeScale:
          incoming = FadeTransition(
            opacity: curve,
            child: ScaleTransition(
              scale: curve.drive(Tween<double>(begin: 0.985, end: 1)),
              child: pageChild,
            ),
          );
        case AppTransitionStyle.hierarchy:
          incoming = SlideTransition(
            textDirection: direction,
            position: curve.drive(
              Tween<Offset>(begin: const Offset(-0.04, 0), end: Offset.zero),
            ),
            child: FadeTransition(opacity: curve, child: pageChild),
          );
      }

      // The covered page moves only a few pixels. Avoid fading or scaling the
      // entire previous screen, which can be costly for glass and chart layers.
      return SlideTransition(
        textDirection: direction,
        position: outgoingCurve.drive(
          Tween<Offset>(begin: Offset.zero, end: const Offset(0.018, 0)),
        ),
        child: incoming,
      );
    },
  );
}
