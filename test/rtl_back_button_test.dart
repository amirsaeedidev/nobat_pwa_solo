import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:datetime/core/widgets/app_buttons.dart';

void main() {
  testWidgets('دکمه بازگشت RTL آیکون سمت راست دارد و فقط callback را اجرا می‌کند', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
        home: Scaffold(
          body: Center(child: RtlBackButton(onTap: () => taps++)),
        ),
      ),
    );

    final hugeIcon = tester.widget<HugeIcon>(find.byType(HugeIcon));
    expect(hugeIcon.icon, HugeIcons.strokeRoundedArrowRight01);
    expect(find.bySemanticsLabel('بازگشت'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('بازگشت'));
    await tester.pump();
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
}
