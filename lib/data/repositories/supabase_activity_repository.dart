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
      'id, type, title, description, actor_name, entity_type, entity_id, entity_reference, '
      'operation_type, is_reversible, undone_by_event_id, created_at';

  static const _legacySelect =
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
    final entityType = row['entity_type']?.toString() ?? '';
    final entityId = row['entity_id']?.toString() ?? '';
    final entityReference = row['entity_reference']?.toString();
    var description = row['description']?.toString() ?? '';
    if (entityType == 'appointments' && entityId.isNotEmpty) {
      // Remove the internal UUID from legacy audit descriptions.
      description = description.replaceAll(' | شناسه: $entityId', '').trim();
      description = description.replaceAll('شناسه: $entityId', '').trim();
    }
    return ActivityLog(
      id: row['id'].toString(),
      type: ActivityType.fromKey(row['type']?.toString() ?? ''),
      title: row['title']?.toString() ?? '',
      description: description,
      actor: row['actor_name']?.toString() ?? '',
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
      entityName: _entityLabel(entityType),
      entityId: entityId,
      entityReference: entityReference,
      operationType: row['operation_type']?.toString(),
      isReversible: reversible,
      undoAction: reversible ? 'cloud_undo' : null,
    );
  }

  Future<List<Map<String, dynamic>>> _fetchRows(String businessId, int limit) async {
    try {
      final rows = await _client
          .from('business_activity_events')
          .select(_select)
          .eq('business_id', businessId)
          .order('created_at', ascending: false)
          .limit(limit);
      return rows.map((row) => Map<String, dynamic>.from(row)).toList(growable: false);
    } on PostgrestException catch (error) {
      // Keep older deployments usable until the accompanying migration is applied.
      if (!error.message.contains('entity_reference')) rethrow;
      final rows = await _client
          .from('business_activity_events')
          .select(_legacySelect)
          .eq('business_id', businessId)
          .order('created_at', ascending: false)
          .limit(limit);
      final mapped = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      final appointmentIds = mapped
          .where((row) => row['entity_type'] == 'appointments')
          .map((row) => row['entity_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();
      if (appointmentIds.isNotEmpty) {
        try {
          final references = await _client
              .from('appointments')
              .select('id, reference')
              .eq('business_id', businessId)
              .inFilter('id', appointmentIds);
          final byId = <String, String>{
            for (final row in references)
              row['id'].toString(): row['reference']?.toString() ?? '',
          };
          for (final row in mapped) {
            if (row['entity_type'] == 'appointments') {
              row['entity_reference'] = byId[row['entity_id']?.toString()];
            }
          }
        } catch (_) {
          // A role that can view activity may not have appointment read access.
        }
      }
      return mapped;
    }
  }

  @override
  Future<List<ActivityLog>> fetchLogs({ActivityType? type, String query = '', int? limit}) async {
    final businessId = await _scope.businessId;
    final rows = await _fetchRows(businessId, (limit ?? 500).clamp(1, 500));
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
              (log.entityReference?.contains(q) ?? false) ||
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
