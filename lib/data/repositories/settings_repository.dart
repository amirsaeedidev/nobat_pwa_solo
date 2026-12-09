import 'dart:typed_data';

import '../mock/app_database.dart';
import '../models/business_settings.dart';

abstract class SettingsRepository {
  Future<BusinessSettings> fetchSettings();

  Future<void> saveSettings(BusinessSettings settings, {String? logTitle, String? logDescription});

  Future<void> saveBookingFormTheme(String themeId);

  Future<String> uploadLocationImage(Uint8List bytes, String extension);

  Future<String> uploadGalleryImage(Uint8List bytes, String extension);
}

class MockSettingsRepository implements SettingsRepository {
  MockSettingsRepository(this._db);

  final AppDatabase _db;

  @override
  Future<BusinessSettings> fetchSettings() async {
    await _db.delay(120);
    return _db.settings;
  }

  @override
  Future<void> saveBookingFormTheme(String themeId) async {}

  @override
  Future<String> uploadLocationImage(Uint8List bytes, String extension) async => '';

  @override
  Future<String> uploadGalleryImage(Uint8List bytes, String extension) async => '';

  @override
  Future<void> saveSettings(BusinessSettings settings, {String? logTitle, String? logDescription}) async {
    await _db.delay(240);
    _db.updateSettings(settings, logTitle: logTitle, logDescription: logDescription);
  }
}
