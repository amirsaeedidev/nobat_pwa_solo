import 'package:flutter/material.dart';

/// Small shared-element flight used by customer list/profile avatars.
/// Keeps the flight child isolated from the surrounding glass/shadow surfaces.
Widget appHeroFlightShuttleBuilder(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection flightDirection,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  final candidate = flightDirection == HeroFlightDirection.push
      ? toHeroContext.widget
      : fromHeroContext.widget;
  final flightChild = candidate is Hero ? candidate.child : candidate;
  return FadeTransition(
    opacity: animation,
    child: RepaintBoundary(child: flightChild),
  );
}
