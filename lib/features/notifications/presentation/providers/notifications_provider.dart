import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/providers/db_bound_provider.dart';
import '../../../../data/mock/app_database.dart';
import '../../../../data/models/activity_log.dart';
import '../../../../core/services/supabase_service.dart';

/// اعلان‌های درون‌برنامه‌ای بر پایه رویدادهای واقعی سامانه.
///
/// - تعداد خوانده‌نشده‌ها از رویدادهای واقعی (Activity) محاسبه می‌شود که با
///   Realtime و CloudSync به‌روز می‌شوند.
/// - زمان آخرین مشاهده برای هر حساب روی دستگاه ذخیره می‌شود.
class NotificationsProvider extends DbBoundProvider {
  NotificationsProvider(AppDatabase db) : super(db) {
    _loadSeenState();
  }

  DateTime? _lastSeenAt;
  bool _seenLoaded = false;

  int get unreadCount {
    if (!_seenLoaded) return 0;
    final seen = _lastSeenAt;
    return db.activityLogs
        .where((log) => seen == null || log.createdAt.isAfter(seen))
        .length;
  }

  List<ActivityLog> get recent => db.activityLogs.take(8).toList(growable: false);

  bool get hasUnread => unreadCount > 0;

  String get _key {
    final userId = SupabaseService.client?.auth.currentUser?.id ?? 'local';
    return 'datetime.notifications.seen.$userId';
  }

  Future<void> _loadSeenState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      _lastSeenAt = raw == null ? null : DateTime.tryParse(raw);
    } catch (_) {
      _lastSeenAt = null;
    } finally {
      _seenLoaded = true;
      notifyListeners();
    }
  }

  /// علامت‌گذاری همه اعلان‌ها به‌عنوان خوانده‌شده (هنگام باز کردن مرکز اعلان‌ها).
  Future<void> markAllSeen() async {
    _lastSeenAt = DateTime.now();
    _seenLoaded = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, _lastSeenAt!.toIso8601String());
    } catch (error) {
      debugPrint('[DateTime][Notifications] persist failed: $error');
    }
  }

  @override
  void onDatabaseChanged() {
    // رویداد جدید از Realtime رسیده است؛ شمارنده به‌صورت زنده به‌روز می‌شود.
    notifyListeners();
  }
}
