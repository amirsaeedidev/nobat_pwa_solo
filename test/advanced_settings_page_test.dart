import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:datetime/app/theme/app_theme.dart';
import 'package:datetime/data/mock/app_database.dart';
import 'package:datetime/data/repositories/settings_repository.dart';
import 'package:datetime/features/settings/presentation/pages/advanced_settings_page.dart';
import 'package:datetime/features/settings/presentation/providers/settings_provider.dart';

import 'support/test_seed.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('dated restriction card renders and opens the Jalali date picker',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = testDatabase();
    final settings = SettingsProvider(MockSettingsRepository(db), db);
    await settings.load();

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: MaterialApp(
          theme: AppTheme.build(settings.palette),
          home: const AdvancedSettingsPage(),
        ),
      ),
    );
    // Bounded frames avoid hanging on continuous glass/shimmer tickers.
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump();

    expect(find.text('افزودن محدودیت تاریخ‌دار'), findsOneWidget);
    expect(find.text('محدودیت تاریخ‌داری ثبت نشده است.'), findsOneWidget);
    expect(find.byType(ErrorWidget), findsNothing);

    final addRestriction = find.text('افزودن محدودیت تاریخ‌دار');
    final screenHeight = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    for (var attempt = 0; attempt < 4; attempt++) {
      final rect = tester.getRect(addRestriction);
      if (rect.top >= 0 && rect.bottom <= screenHeight) break;
      await tester.drag(
        find.byType(Scrollable).first,
        Offset(0, rect.bottom > screenHeight ? -420 : 420),
      );
      await tester.pump(const Duration(milliseconds: 120));
    }
    await tester.tap(addRestriction, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump();

    expect(find.text('انتخاب تاریخ محدودیت'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
