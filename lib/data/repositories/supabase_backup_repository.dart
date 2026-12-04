import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/business_backup.dart';
import 'supabase_employee_repository.dart';

/// پشتیبان‌گیری از داده‌های مجموعه در Supabase.
///
/// - `maybeAutoBackup` روزی یک‌بار (در اولین ورود هر روز) نسخه خودکار می‌سازد.
/// - نسخه‌های دستی از صفحه پشتیبان‌گیری ساخته و دانلود می‌شوند.
class SupabaseBackupRepository {
  SupabaseBackupRepository(this._client, this._scope);

  final SupabaseClient _client;
  final SupabaseEmployeeTenantScope _scope;

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    final businessId = await _scope.businessId;
    final response = await _client.functions.invoke(
      'backup',
      body: {'business_id': businessId, ...body},
    );
    final data = response.data;
    final payload = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    if (response.status >= 400 || payload['error'] != null) {
      throw StateError('عملیات پشتیبان‌گیری انجام نشد.');
    }
    return payload;
  }

  Future<List<BusinessBackup>> list() async {
    final payload = await _invoke({'action': 'list'});
    final rows = payload['backups'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((row) => BusinessBackup.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  Future<BusinessBackup> create({bool manual = true}) async {
    final payload = await _invoke({'action': 'create', 'kind': manual ? 'manual' : 'auto'});
    final row = payload['backup'];
    if (row is! Map) throw StateError('نسخه پشتیبان ساخته نشد.');
    return BusinessBackup.fromJson(Map<String, dynamic>.from(row));
  }

  Future<Map<String, dynamic>> download(String backupId) async {
    final payload = await _invoke({'action': 'download', 'backup_id': backupId});
    final row = payload['backup'];
    if (row is! Map) throw StateError('نسخه پشتیبان پیدا نشد.');
    final map = Map<String, dynamic>.from(row);
    final data = map['payload'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  /// اگر آخرین نسخه خودکار قدیمی‌تر از ۲۴ ساعت باشد، نسخه جدید می‌سازد.
  Future<BusinessBackup?> maybeAutoBackup() async {
    final backups = await list();
    final lastAuto = backups.where((backup) => !backup.isManual).toList();
    if (lastAuto.isNotEmpty &&
        DateTime.now().difference(lastAuto.first.createdAt) < const Duration(hours: 24)) {
      return null;
    }
    return create(manual: false);
  }
}
