import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Displays the custom glass offline artwork whenever the device has no
/// active network interface. Keeps the underlying page and its state alive.
class OfflineConnectionOverlay extends StatefulWidget {
  const OfflineConnectionOverlay({super.key, required this.child});

  final Widget child;

  @override
  State<OfflineConnectionOverlay> createState() => _OfflineConnectionOverlayState();
}

class _OfflineConnectionOverlayState extends State<OfflineConnectionOverlay> {
  late final StreamSubscription<List<ConnectivityResult>> _subscription;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    Connectivity().checkConnectivity().then(_update).catchError((_) {});
    _subscription = Connectivity().onConnectivityChanged.listen(_update);
  }

  void _update(List<ConnectivityResult> results) {
    if (!mounted) return;
    final disconnected = results.isEmpty ||
        results.every((result) => result == ConnectivityResult.none);
    if (_offline != disconnected) setState(() => _offline = disconnected);
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_offline)
          Positioned.fill(
            child: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: SvgPicture.asset(
                      'assets/No Internet Glass.svg',
                      width: 300,
                      height: 340,
                      fit: BoxFit.contain,
                      semanticsLabel: 'اینترنت قطع است',
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
