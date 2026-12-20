import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../../../core/models/app_failure.dart';

import '../../../../data/models/business_settings.dart';
import '../../../../data/repositories/business_settings_repository.dart';

/// Remote-only state for the business identity/contact settings screen.
class BusinessSettingsProvider extends ChangeNotifier {
  BusinessSettingsProvider(this._repository) {
    _authSubscription = _repository.authChanges.listen((_) => load());
    load();
  }

  final BusinessSettingsRepository _repository;
  StreamSubscription<void>? _authSubscription;

  BusinessSettings? _settings;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;
  int _generation = 0;

  BusinessSettings? get settings => _settings;
  bool get loading => _loading;
  bool get saving => _saving;
  String? get loadError => _loadError;

  Future<void> load() async {
    final generation = ++_generation;
    _loading = true;
    _settings = null; // Never expose a previous tenant while another session is loading.
    _loadError = null;
    notifyListeners();
    try {
      final result = await _repository.fetchSettings();
      if (generation != _generation) return;
      _settings = result;
    } catch (error, stackTrace) {
      if (generation != _generation) return;
      _settings = null;
      _loadError = FaError.message(error, fallback: 'دریافت اطلاعات مجموعه ناموفق بود. دوباره تلاش کنید.');
      debugPrint('[DateTime][BusinessSettings] Remote load failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (generation == _generation) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  /// Keep the identity provider cache current without rebuilding active edit forms.
  void syncCloudflareTurnstile(bool enabled) {
    final current = _settings;
    if (current != null) {
      _settings = current.copyWith(cloudflareTurnstileEnabled: enabled);
    }
  }

  Future<String> uploadLogo(Uint8List bytes, String extension) =>
      _repository.uploadLogo(bytes, extension);

  Future<void> deleteLogo(String publicUrl) => _repository.deleteLogo(publicUrl);

  Future<String> uploadBankLogo(Uint8List bytes, String extension) =>
      _repository.uploadBankLogo(bytes, extension);

  Future<void> saveBusiness(BusinessSettings settings) async {
    _saving = true;
    _loadError = null;
    notifyListeners();
    try {
      await _repository.saveSettings(settings);
      _settings = await _repository.fetchSettings();
    } catch (error, stackTrace) {
      _loadError = FaError.message(error, fallback: 'ذخیره اطلاعات مجموعه ناموفق بود. دوباره تلاش کنید.');
      debugPrint('[DateTime][BusinessSettings] Remote save failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
