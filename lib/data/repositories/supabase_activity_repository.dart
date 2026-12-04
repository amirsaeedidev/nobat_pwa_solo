import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/activity_log.dart';
import '../models/enums.dart';
import 'activity_repository.dart';
import 'supabase_employee_repository.dart';

/// گزارش فعالیت‌های ابری؛ رویدادها از `business_activity_events` خوانده
/// می‌شوند و بازگردانی از طریق RPC اتمیک `undo_business_activity_event`
/// انجام می‌شود.
class SupabaseActivityRepository implements ActivityRepository {
  SupabaseActivityRepository(this._client, this._scope);

  final SupabaseClient _client;
  final SupabaseEmployeeTenantScope _scope;

  static const _select =
      'id, type, title, description, actor_name, entity_type, entity_id, '
      'operation_type, is_reversible, undone_by_event_id, created_at';

  static String _entityLabel(String entityType) => switch (entityType) {
        'appointments' => 'نوبت',
        'customers' => 'مشتری',
        'services' || 'service_categories' => 'خدمت',
        'finance' => 'امور مالی',
        'settings' => 'تنظیمات',
        'employees' => 'پرسنل',
        'business_holidays' => 'تعطیلات',
        _ => 'سامانه',
      };

  ActivityLog _map(Map<String, dynamic> row) {
    final undone = row['undone_by_event_id'] != null;
    final reversible = row['is_reversible'] == true && !undone;
    return ActivityLog(
      id: row['id'].toString(),
      type: ActivityType.fromKey(row['type']?.toString() ?? ''),
      title: row['title']?.toString() ?? '',
      description: row['description']?.toString() ?? '',
      actor: row['actor_name']?.toString() ?? '',
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
      entityName: _entityLabel(row['entity_type']?.toString() ?? ''),
      entityId: row['entity_id']?.toString() ?? '',
      operationType: row['operation_type']?.toString(),
      isReversible: reversible,
      undoAction: reversible ? 'cloud_undo' : null,
    );
  }

  @override
  Future<List<ActivityLog>> fetchLogs({ActivityType? type, String query = '', int? limit}) async {
    final businessId = await _scope.businessId;
    var request = _client
        .from('business_activity_events')
        .select(_select)
        .eq('business_id', businessId)
        .order('created_at', ascending: false);
    request = request.limit((limit ?? 500).clamp(1, 500));
    final rows = await request;
    final q = query.trim();
    final logs = rows
        .map((row) => _map(Map<String, dynamic>.from(row)))
        .where((log) {
          if (type != null && log.type != type) return false;
          if (q.isEmpty) return true;
          return log.title.contains(q) ||
              log.description.contains(q) ||
              log.actor.contains(q) ||
              log.entityName.contains(q) ||
              log.entityId.contains(q) ||
              log.operationLabel.contains(q) ||
              (log.operationType?.contains(q) ?? false);
        })
        .toList(growable: false);
    return logs;
  }

  @override
  Future<List<ActivityLog>> fetchRecent({int limit = 6}) => fetchLogs(limit: limit);

  /// بازگردانی یک رویداد با RPC اتمیک؛ خطای واقعی سرور برگردانده می‌شود.
  Future<void> undoEvent(String eventId) async {
    await _client.rpc('undo_business_activity_event', params: {
      'p_event_id': eventId,
    });
  }
}
