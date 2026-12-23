import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';

/// Lightweight app-wide route motion.
///
/// Uses compositor-friendly translation/fade only. The previous route receives
/// a subtle parallax shift through [secondaryAnimation]. Main shell destinations
/// remain NoTransitionPage so tab changes do not animate or recreate their stack.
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
    if (MediaQuery.disableAnimationsOf(context)) return child;

    final direction = Directionality.of(context);
    final isCupertino = route is CupertinoPageRoute;
    final incomingOffset = direction == TextDirection.rtl
        ? const Offset(0.045, 0)
        : const Offset(-0.045, 0);
    final outgoingOffset = direction == TextDirection.rtl
        ? const Offset(-0.025, 0)
        : const Offset(0.025, 0);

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
      position: secondary.drive(Tween<Offset>(begin: Offset.zero, end: outgoingOffset)),
      child: SlideTransition(
        textDirection: direction,
        position: primary.drive(
          Tween<Offset>(begin: isCupertino ? Offset.zero : incomingOffset, end: Offset.zero),
        ),
        child: FadeTransition(opacity: primary, child: child),
      ),
    );
  }
}

/// Reusable hero shuttle: keeps the flight visually simple and avoids
/// rebuilding expensive glass/shadow decoration while an element is in flight.
Widget appHeroFlightShuttle(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection flightDirection,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  final hero = flightDirection == HeroFlightDirection.push
      ? toHeroContext.widget
      : fromHeroContext.widget;
  return FadeTransition(
    opacity: animation,
    child: RepaintBoundary(child: hero),
  );
}


/// Route-specific motion styles for forms, details and modal-like routes.
/// Forward is 300ms; reverse is intentionally faster at 260ms.
enum AppTransitionStyle { hierarchy, sharedAxis, bottomSheet, fadeScale }

CustomTransitionPage<T> appTransitionPage<T>({
  required LocalKey key,
  required Widget child,
  AppTransitionStyle style = AppTransitionStyle.hierarchy,
}) {
  return CustomTransitionPage<T>(
    key: key,
    child: child,
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    opaque: true,
    barrierDismissible: false,
    transitionsBuilder: (context, animation, secondaryAnimation, pageChild) {
      if (MediaQuery.disableAnimationsOf(context)) return pageChild;
      final curve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      switch (style) {
        case AppTransitionStyle.sharedAxis:
          final rtl = Directionality.of(context) == TextDirection.rtl;
          final begin = rtl ? const Offset(0.12, 0) : const Offset(-0.12, 0);
          return SlideTransition(
            textDirection: Directionality.of(context),
            position: curve.drive(Tween<Offset>(begin: begin, end: Offset.zero)),
            child: FadeTransition(opacity: curve, child: pageChild),
          );
        case AppTransitionStyle.bottomSheet:
          return SlideTransition(
            position: curve.drive(
              Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero),
            ),
            child: FadeTransition(opacity: curve, child: pageChild),
          );
        case AppTransitionStyle.fadeScale:
          return FadeTransition(
            opacity: curve,
            child: ScaleTransition(
              scale: curve.drive(Tween<double>(begin: 0.96, end: 1)),
              child: pageChild,
            ),
          );
        case AppTransitionStyle.hierarchy:
          final rtl = Directionality.of(context) == TextDirection.rtl;
          final begin = rtl ? const Offset(0.045, 0) : const Offset(-0.045, 0);
          return SlideTransition(
            textDirection: Directionality.of(context),
            position: curve.drive(Tween<Offset>(begin: begin, end: Offset.zero)),
            child: FadeTransition(opacity: curve, child: pageChild),
          );
      }
    },
  );
}
