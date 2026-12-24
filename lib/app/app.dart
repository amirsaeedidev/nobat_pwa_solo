import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import '../features/auth/presentation/auth_gate.dart';
import '../features/settings/presentation/providers/settings_provider.dart';
import '../data/mock/app_database.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';
import 'theme/app_palette.dart';

/// ریشه برنامه با پشتیبانی کامل RTL و تم پویا.
class DateTimeApp extends StatefulWidget {
  const DateTimeApp({super.key});

  @override
  State<DateTimeApp> createState() => _DateTimeAppState();
}

class _DateTimeAppState extends State<DateTimeApp> {
  late final _router = buildRouter(context.read<AppDatabase>());

  @override
  Widget build(BuildContext context) {
    final palette = context.select<SettingsProvider, AppPalette>((p) => p.palette);
    return MaterialApp.router(
      title: 'DataDate — مدیریت نوبت‌دهی',
      debugShowCheckedModeBanner: false,
      routerConfig: _router,
      theme: AppTheme.build(palette, formAccentColor: context.select<SettingsProvider, Color>((p) => p.formAccentColor)),
      locale: const Locale('fa', 'IR'),
      supportedLocales: const [Locale('fa', 'IR'), Locale('en', 'US')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: 1,
            maxScaleFactor: 1.2,
            child: LiquidGlassLayer(
              settings: LiquidGlassSettings.ios27Regular(
                brightness: Theme.of(context).brightness,
                tintAmount: 0,
              ),
              defaultAppearance: LiquidGlassAppearance.ios27Regular(
                brightness: Theme.of(context).brightness,
              ),
              child: SupabaseAuthGate(child: child ?? const SizedBox.shrink()),
            ),
          ),
        );
      },
    );
  }
}
