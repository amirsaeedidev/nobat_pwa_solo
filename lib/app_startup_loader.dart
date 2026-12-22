import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Lightweight first Flutter frame shown while Supabase and app services initialize.
/// Android's native launch screen remains responsible for the earliest OS startup frame.
class AppStartupLoader extends StatelessWidget {
  const AppStartupLoader({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Color(0xFFFFF8F3),
        body: Center(
          child: SizedBox(
            width: 230,
            height: 261,
            child: SvgPicture.asset(
              'assets/Prismatic Glass Loader (1).svg',
              fit: BoxFit.contain,
              semanticsLabel: 'در حال راه‌اندازی برنامه',
            ),
          ),
        ),
      ),
    );
  }
}
