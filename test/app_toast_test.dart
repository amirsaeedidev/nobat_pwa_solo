import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/app/theme/app_palette.dart';
import '../lib/core/widgets/feedback.dart';

void main() {
  Widget host({bool reducedMotion = false, double width = 390}) {
    return MaterialApp(
      theme: ThemeData(extensions: const [AppPalette.creamBrown]),
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, 700), disableAnimations: reducedMotion),
        child: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => AppToast.showSuccess(context, 'اطلاعات ذخیره شد'),
                child: const Text('نمایش پیام'),
              ),
            ),
          ),
          bottomNavigationBar: const SizedBox(height: 64),
        ),
      ),
    );
  }

  testWidgets('shows themed glass success toast and auto-dismisses', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.text('نمایش پیام'));
    await tester.pump();
    expect(find.text('اطلاعات ذخیره شد'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Let the entrance transition finish before measuring the visible duration.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 3));
    // Allow the dismissal transition to finish.
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('اطلاعات ذخیره شد'), findsNothing);
  });

  testWidgets('queues rapid messages without abruptly hiding the active one', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [AppPalette.creamBrown]),
      home: Scaffold(
        body: Builder(builder: (context) => TextButton(
          onPressed: () {
            AppToast.showInfo(context, 'پیام اول');
            AppToast.showWarning(context, 'پیام دوم طولانی برای تست صف');
          },
          child: const Text('ارسال پشت سر هم'),
        )),
      ),
    ));
    await tester.tap(find.text('ارسال پشت سر هم'));
    await tester.pump();
    expect(find.text('پیام اول'), findsOneWidget);
    expect(find.text('پیام دوم طولانی برای تست صف'), findsNothing);

    // The queued snackbar starts its own three-second timer after entrance.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('پیام دوم طولانی برای تست صف'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supports reduced motion and wide layout without exceptions', (tester) async {
    await tester.pumpWidget(host(reducedMotion: true, width: 1280));
    await tester.tap(find.text('نمایش پیام'));
    await tester.pump();
    expect(find.text('اطلاعات ذخیره شد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
