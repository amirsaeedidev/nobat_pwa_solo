import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/cloud_sync_service.dart';
import '../../backup/presentation/providers/backup_provider.dart';
import '../../../data/mock/app_database.dart';
import '../../../data/repositories/supabase_auth_repository.dart';
import '../../activity_logs/presentation/providers/activity_provider.dart';
import '../../appointments/presentation/providers/appointments_provider.dart';
import '../../booking/presentation/providers/booking_provider.dart';
import '../../calendar/presentation/providers/calendar_provider.dart';
import '../../customers/presentation/providers/customers_provider.dart';
import '../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../reports/presentation/providers/reports_provider.dart';
import '../../services/presentation/providers/services_provider.dart';
import '../../settings/presentation/providers/business_settings_provider.dart';
import '../../settings/presentation/providers/settings_provider.dart';
import '../../sms/presentation/providers/sms_provider.dart';
import 'pages/auth_page.dart';

/// صفحه انتظار کوتاه تا پایان اولین همگام‌سازی داده ابری.
class _CloudLoadingPage extends StatelessWidget {
  const _CloudLoadingPage();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 34, height: 34, child: CircularProgressIndicator(strokeWidth: 2.6)),
            SizedBox(height: 14),
            Text('در حال دریافت داده‌های آرایشگاه…', style: TextStyle(fontSize: 12.5)),
          ],
        ),
      ),
    );
  }
}

/// نگهبان نشست ابری.
///
/// - اگر Supabase پیکربندی نشده باشد، صفحه راه‌اندازی نمایش داده می‌شود و
///   این نگهبان وارد عمل نمی‌شود.
/// - اگر پیکربندی شده باشد و نشستی وجود نداشته باشد، صفحه ورود مالک نمایش
///   داده می‌شود.
/// - با ورود/خروج، داده‌های همه Providerها دوباره از سامانه ابری بارگذاری
///   می‌شوند تا وضعیت قبلی نشست باقی نماند.
class SupabaseAuthGate extends StatefulWidget {
  const SupabaseAuthGate({super.key, required this.child});

  final Widget child;

  @override
  State<SupabaseAuthGate> createState() => _SupabaseAuthGateState();
}

class _SupabaseAuthGateState extends State<SupabaseAuthGate> {
  StreamSubscription<AuthState>? _subscription;
  String? _userId;
  bool _ready = true;

  @override
  void initState() {
    super.initState();
    final auth = context.read<SupabaseAuthRepository?>();
    _userId = auth?.currentUser?.id;
    _subscription = auth?.onAuthStateChange.listen(_onAuthStateChanged);
    if (_userId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _startCloudSync();
        if (mounted) _reloadProviders();
      });
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _onAuthStateChanged(AuthState state) {
    final userId = state.session?.user.id;
    if (userId == _userId) return;
    setState(() => _userId = userId);
    if (userId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _startCloudSync();
        if (mounted) _reloadProviders();
      });
    } else {
      context.read<CloudSyncService?>()?.stop();
    }
  }

  /// شروع همگام‌سازی ابری و اشتراک Realtime برای همین نشست.
  /// تا پایان اولین Sync، صفحه انتظار نمایش داده می‌شود تا فرم‌ها با
  /// شناسه‌های واقعی سرور کار کنند.
  Future<void> _startCloudSync() async {
    final sync = context.read<CloudSyncService?>();
    if (sync == null || !mounted) return;
    final db = context.read<AppDatabase>();
    setState(() => _ready = false);
    try {
      await sync.start(db);
      // پشتیبان‌گیری خودکار روزانه (در صورت قدیمی بودن آخرین نسخه).
      unawaited(context.read<BackupProvider>().maybeAutoBackup());
    } catch (error) {
      debugPrint('[DateTime][CloudSync] start failed: $error');
    } finally {
      if (mounted) setState(() => _ready = true);
    }
  }

  void _reloadProviders() {
    if (!mounted) return;
    void reload(void Function() load) {
      try {
        load();
      } catch (_) {
        // Providers show their own error state when the remote call fails.
      }
    }

    reload(context.read<SettingsProvider>().load);
    reload(context.read<BusinessSettingsProvider>().load);
    reload(context.read<DashboardProvider>().load);
    reload(context.read<AppointmentsProvider>().load);
    reload(context.read<CalendarProvider>().load);
    reload(context.read<CustomersProvider>().load);
    reload(context.read<ServicesProvider>().load);
    reload(context.read<SmsProvider>().load);
    reload(context.read<ReportsProvider>().load);
    reload(context.read<ActivityProvider>().load);
    reload(context.read<BookingProvider>().loadServices);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<SupabaseAuthRepository?>();
    if (auth == null) return widget.child;
    if (_userId == null) return const AuthPage();
    if (!_ready) return const _CloudLoadingPage();
    return widget.child;
  }
}
