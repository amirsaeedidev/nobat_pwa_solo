import 'package:flutter/foundation.dart';

import '../../../../data/models/business_backup.dart';
import '../../../../data/repositories/supabase_backup_repository.dart';

/// وضعیت صفحه پشتیبان‌گیری.
class BackupProvider extends ChangeNotifier {
  BackupProvider(this._repository);

  final SupabaseBackupRepository _repository;

  List<BusinessBackup> _backups = const [];
  bool _loading = true;
  bool _creating = false;
  String? _error;

  List<BusinessBackup> get backups => _backups;
  bool get loading => _loading;
  bool get creating => _creating;
  String? get error => _error;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _backups = await _repository.list();
    } catch (error) {
      _error = 'دریافت فهرست پشتیبان‌ها ممکن نشد؛ اتصال را بررسی کنید.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<BusinessBackup?> createNow() async {
    _creating = true;
    notifyListeners();
    try {
      final backup = await _repository.create(manual: true);
      await load();
      return backup;
    } finally {
      _creating = false;
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>> download(String backupId) => _repository.download(backupId);

  Future<void> maybeAutoBackup() async {
    try {
      await _repository.maybeAutoBackup();
    } catch (error) {
      debugPrint('[DateTime][Backup] auto backup skipped: $error');
    }
  }
}
