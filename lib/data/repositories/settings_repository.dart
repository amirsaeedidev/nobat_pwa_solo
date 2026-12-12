import 'dart:typed_data';

import '../mock/app_database.dart';
import '../models/business_settings.dart';

abstract class SettingsRepository {
  Future<BusinessSettings> fetchSettings();

  Future<void> saveSettings(BusinessSettings settings, {String? logTitle, String? logDescription});

  /// Saves hours, holidays and booking/notification rules without changing profile data.
  Future<void> saveOperations(BusinessSettings settings, {String? logTitle, String? logDescription});

  Future<String> uploadLocationImage(Uint8List bytes, String extension);

  Future<String> fetchBookingFormTheme();

  Future<void> saveBookingFormTheme(String themeId);

  Future<List<String>> fetchBookingFormGallery();
  Future<String> uploadGalleryImage(Uint8List bytes, String extension);
  Future<void> saveBookingFormGallery(List<String> imagePaths);
  Future<void> deleteGalleryImage(String imagePath);
  String galleryImageUrl(String imagePath);
}

class MockSettingsRepository implements SettingsRepository {
  MockSettingsRepository(this._db);

  final AppDatabase _db;
  String _bookingFormThemeId = 'pastel_pink';

  @override
  Future<BusinessSettings> fetchSettings() async {
    await _db.delay(120);
    return _db.settings;
  }

  @override
  Future<void> saveOperations(BusinessSettings settings, {String? logTitle, String? logDescription}) async {
    await _db.delay(240);
    _db.updateSettings(settings, logTitle: logTitle, logDescription: logDescription);
  }

  @override
  Future<String> uploadLocationImage(Uint8List bytes, String extension) async => '';

  @override
  Future<String> fetchBookingFormTheme() async => _bookingFormThemeId;

  @override
  Future<void> saveBookingFormTheme(String themeId) async { _bookingFormThemeId = themeId; }

  @override
  Future<List<String>> fetchBookingFormGallery() async => const [];
  @override
  Future<String> uploadGalleryImage(Uint8List bytes, String extension) async => '';
  @override
  Future<void> saveBookingFormGallery(List<String> imagePaths) async {}
  @override
  Future<void> deleteGalleryImage(String imagePath) async {}
  @override
  String galleryImageUrl(String imagePath) => imagePath;

  @override
  Future<void> saveSettings(BusinessSettings settings, {String? logTitle, String? logDescription}) async {
    await _db.delay(240);
    _db.updateSettings(settings, logTitle: logTitle, logDescription: logDescription);
  }
}
