import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/providers/db_bound_provider.dart';
import '../../../../data/mock/app_database.dart';
import '../../../../data/models/activity_log.dart';
import '../../../../data/repositories/supabase_employee_repository.dart';

/// اعلان‌های درون‌برنامه‌ای از رویدادهای ابری مجموعه ساخته می‌شوند.
/// وضعیت خوانده‌شدن هر رویداد برای حساب کاربری در Supabase نگهداری می‌شود
/// تا بین دستگاه‌های واردشده با همان حساب یکسان باشد.
class NotificationsProvider extends DbBoundProvider {
  NotificationsProvider(
    AppDatabase db,
    this._client,
    this._scope,
  ) : super(db) {
    _initialize();
  }

  final SupabaseClient _client;
  final SupabaseEmployeeTenantScope _scope;
  final Set<String> _readIds = <String>{};
  RealtimeChannel? _channel;
  bool _seenLoaded = false;
  bool _disposed = false;
  int _loadGeneration = 0;

  String get _userId {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw StateError('برای مشاهده اعلان‌ها باید وارد حساب شوید.');
    return id;
  }

  int get unreadCount {
    if (!_seenLoaded) return 0;
    return db.activityLogs.where((log) => !_readIds.contains(log.id)).length;
  }

  List<ActivityLog> get recent => db.activityLogs.take(8).toList(growable: false);
  bool get hasUnread => unreadCount > 0;
  bool isRead(String notificationId) => _readIds.contains(notificationId);

  Future<void> _initialize() async {
    await _loadReadState();
    if (_disposed) return;
    try {
      final userId = _userId;
      _channel = _client
          .channel('notification-read-state-$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'notification_read_states',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (_) => _loadReadState(),
          )
          .subscribe();
    } catch (error) {
      debugPrint('[DateTime][Notifications] realtime subscribe failed: $error');
    }
  }

  Future<void> _loadReadState() async {
    final generation = ++_loadGeneration;
    try {
      final businessId = await _scope.businessId;
      final rows = await _client
          .from('notification_read_states')
          .select('activity_event_id')
          .eq('business_id', businessId)
          .eq('user_id', _userId);
      if (_disposed || generation != _loadGeneration) return;
      _readIds
        ..clear()
        ..addAll(rows.map((row) => row['activity_event_id'].toString()));
    } catch (error) {
      debugPrint('[DateTime][Notifications] read state load failed: $error');
    } finally {
      if (!_disposed && generation == _loadGeneration) {
        _seenLoaded = true;
        notifyListeners();
      }
    }
  }

  /// تمام اعلان‌های موجود را در سرور خوانده‌شده می‌کند.
  /// تغییر محلی تنها پس از تأیید موفق Supabase اعمال می‌شود.
  Future<void> markAllSeen() async {
    final logs = db.activityLogs;
    if (logs.isEmpty || _client.auth.currentUser == null) return;
    final businessId = await _scope.businessId;
    final userId = _userId;
    final now = DateTime.now().toUtc().toIso8601String();
    final rows = logs.map((log) => <String, dynamic>{
      'business_id': businessId,
      'user_id': userId,
      'activity_event_id': log.id,
      'read_at': now,
      'updated_at': now,
    }).toList(growable: false);

    await _client.from('notification_read_states').upsert(
      rows,
      onConflict: 'business_id,user_id,activity_event_id',
    );
    _readIds.addAll(logs.map((log) => log.id));
    _seenLoaded = true;
    notifyListeners();
  }

  @override
  void onDatabaseChanged() {
    // رویداد جدید از CloudSync می‌آید؛ وضعیت خواندن از Supabase دوباره خوانده می‌شود.
    _loadReadState();
  }

  @override
  void dispose() {
    _disposed = true;
    _channel?.unsubscribe();
    super.dispose();
  }
}
