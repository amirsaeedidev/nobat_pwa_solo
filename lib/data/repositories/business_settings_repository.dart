import 'dart:async';
import 'dart:typed_data';

import '../models/business_settings.dart';

/// Persistence boundary for the business identity/contact profile only.
/// Booking rules, schedules, and visual themes deliberately use separate flows.
abstract class BusinessSettingsRepository {
  Stream<void> get authChanges;

  Future<BusinessSettings> fetchSettings();

  Future<void> saveSettings(BusinessSettings settings);

  Future<String> uploadLogo(Uint8List bytes, String extension);\n  Future<void> deleteLogo(String publicUrl);
  Future<String> uploadBankLogo(Uint8List bytes, String extension);
}

class UnavailableBusinessSettingsRepository implements BusinessSettingsRepository {
  StateError _unavailable() => StateError(
        'برای مشاهده یا ویرایش اطلاعات مجموعه، اتصال Supabase و نشست معتبر لازم است.',
      );

  @override
  Stream<void> get authChanges => const Stream<void>.empty();

  @override
  Future<BusinessSettings> fetchSettings() async => throw _unavailable();

  @override
  Future<void> saveSettings(BusinessSettings settings) async => throw _unavailable();

  @override
  Future<String> uploadLogo(Uint8List bytes, String extension) async => throw _unavailable();\n  @override\n  Future<void> deleteLogo(String publicUrl) async => throw _unavailable();
  @override
  Future<String> uploadBankLogo(Uint8List bytes, String extension) async => throw _unavailable();
}
