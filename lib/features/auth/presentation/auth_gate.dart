import 'dart:async';


import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app_startup_loader.dart';
import '../../../core/services/cloud_sync_service.dart';
import '../../../data/mock/app_database.dart';
import '../../../data/repositories/supabase_auth_repository.dart';
import '../../activity_logs/presentation/providers/activity_provider.dart';
import '../../appointments/presentation/providers/appointments_provider.dart';
import '../../calendar/presentation/providers/calendar_provider.dart';
import '../../customers/presentation/providers/customers_provider.dart';
import '../../dashboard/presentation/providers/dashboard_provider.dart';
import '../../reports/presentation/providers/reports_provider.dart';
import '../../services/presentation/providers/services_provider.dart';
import '../../settings/presentation/providers/business_settings_provider.dart';
import '../../settings/presentation/providers/settings_provider.dart';
import '../../sms/presentation/providers/sms_provider.dart';
import 'pages/auth_page.dart';

/// لودر مشترک برای همگام‌سازی اولیه مجموعه.
class _CloudLoadingPage extends StatelessWidget {
  const _CloudLoadingPage();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFFFFF8F3),
      body: SafeArea(
        child: Center(
          child: AppLoadingView(message: 'در حال دریافت اطلاعات مجموعه'),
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
    _ready = _userId == null;
    _subscription = auth?.onAuthStateChange.listen(_onAuthStateChanged);
    if (_userId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _startCloudSync();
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
    setState(() {
      _userId = userId;
      _ready = userId == null;
    });
    if (userId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _startCloudSync();
      });
    } else {
      context.read<CloudSyncService?>()?.stop();
    }
  }

  /// شروع همگام‌سازی ابری و اشتراک Realtime برای همین نشست.
  /// تا پایان اولین Sync، صفحه انتظار نمایش داده می‌شود تا فرم‌ها با
  /// شناسه‌های واقعی سرور کار کنند.
  Future<void> _startCloudSync() async {
    if (!mounted) return;
    final sync = context.read<CloudSyncService?>();
    final db = context.read<AppDatabase>();
    setState(() => _ready = false);

    try {
      if (sync != null) {
        try {
          await sync.start(db);
        } catch (error) {
          debugPrint('[DateTime][CloudSync] start failed: $error');
        }
      }
      // Keep the shared loader visible until the initial data requests finish.
      await _reloadProviders();
    } finally {
      if (mounted) setState(() => _ready = true);
    }
  }

  Future<void> _reloadProviders() async {
    if (!mounted) return;

    Future<void> safeLoad(Future<void> Function() load) async {
      try {
        await load();
      } catch (error) {
        debugPrint('[DateTime][InitialData] provider load failed: $error');
      }
    }

    await Future.wait<void>([
      safeLoad(context.read<SettingsProvider>().load),
      safeLoad(context.read<BusinessSettingsProvider>().load),
      safeLoad(context.read<DashboardProvider>().load),
      safeLoad(context.read<AppointmentsProvider>().load),
      safeLoad(context.read<CalendarProvider>().load),
      safeLoad(context.read<CustomersProvider>().load),
      safeLoad(context.read<ServicesProvider>().load),
      safeLoad(context.read<SmsProvider>().load),
      safeLoad(context.read<ReportsProvider>().load),
      safeLoad(context.read<ActivityProvider>().load),
    ]);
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
