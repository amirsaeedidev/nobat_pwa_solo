import 'package:flutter/material.dart';

/// صفحه راه‌اندازی اولیه وقتی Supabase پیکربندی نشده است.
///
/// در این نسخه هیچ داده نمایشی وجود ندارد؛ تا زمانی که مقادیر `.env` تنظیم
/// نشود، برنامه فقط همین راهنما را نشان می‌دهد.
class SupabaseRequiredApp extends StatelessWidget {
  const SupabaseRequiredApp({super.key});

  @override
  Widget build(BuildContext context) {
    const background = Color(0xFFFFF8F3);
    const surface = Colors.white;
    const primary = Color(0xFF642CA9);
    const bright = Color(0xFFFF36AB);
    const textPrimary = Color(0xFF38251F);
    const textMuted = Color(0xFF8A746A);

    return MaterialApp(
      title: 'DateTime — راه‌اندازی',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: background,
        fontFamily: 'Vazirmatn',
        colorScheme: ColorScheme.fromSeed(seedColor: primary),
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: RichText(
                          text: const TextSpan(
                            children: [
                              TextSpan(
                                text: 'Date',
                                style: TextStyle(
                                  fontFamily: 'Lalezar',
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  color: textPrimary,
                                ),
                              ),
                              TextSpan(
                                text: 'Time',
                                style: TextStyle(
                                  fontFamily: 'Lalezar',
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  color: bright,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'اتصال به سامانه ابری لازم است',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: textPrimary),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'این نسخه هیچ داده نمایشی محلی ندارد. برای استفاده، مقادیر Supabase را در فایل .env وارد کنید و برنامه را با --dart-define-from-file=.env بسازید.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: textMuted, height: 1.9),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE8D8CD)),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('۱) ساخت پروژه Supabase و پر کردن .env',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textPrimary)),
                            SizedBox(height: 6),
                            Text('SUPABASE_ENABLED=true\nSUPABASE_URL=https://<project>.supabase.co\nSUPABASE_PUBLISHABLE_KEY=sb_publishable_...\nPUBLIC_SLUG=my-salon',
                                style: TextStyle(fontSize: 11, color: textMuted, height: 1.9)),
                            SizedBox(height: 10),
                            Text('۲) اجرای Migrationها و Deploy توابع',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textPrimary)),
                            SizedBox(height: 6),
                            Text('supabase db push\nsupabase functions deploy public-booking\nsupabase functions deploy send-sms\nsupabase functions deploy melipayamak',
                                style: TextStyle(fontSize: 11, color: textMuted, height: 1.9)),
                            SizedBox(height: 10),
                            Text('۳) ساخت اپ با فایل محیطی',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textPrimary)),
                            SizedBox(height: 6),
                            Text('flutter build web --release --dart-define-from-file=.env',
                                style: TextStyle(fontSize: 11, color: textMuted, height: 1.9)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
