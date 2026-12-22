import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app/app.dart';
import 'app_startup_loader.dart';
import 'core/services/cloud_sync_service.dart';
import 'core/services/supabase_service.dart';
import 'data/mock/app_database.dart';
import 'data/repositories/activity_repository.dart';
import 'data/repositories/appointment_repository.dart';
import 'data/repositories/business_settings_repository.dart';
import 'data/repositories/customer_repository.dart';
import 'data/repositories/dashboard_repository.dart';
import 'data/repositories/service_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/sms_repository.dart';
import 'data/repositories/supabase_activity_repository.dart';
import 'data/repositories/supabase_appointment_repository.dart';
import 'data/repositories/supabase_customer_repository.dart';
import 'data/repositories/supabase_dashboard_repository.dart';
import 'data/repositories/supabase_employee_repository.dart';
import 'data/repositories/supabase_finance_repository.dart';
import 'data/repositories/supabase_repository.dart';
import 'data/repositories/supabase_service_catalog_repository.dart';
import 'data/repositories/supabase_settings_repository.dart';
import 'data/repositories/supabase_sms_repository.dart';
import 'data/repositories/supabase_auth_repository.dart';
import 'features/activity_logs/presentation/providers/activity_provider.dart';
import 'features/appointments/presentation/providers/appointments_provider.dart';
import 'features/calendar/presentation/providers/calendar_provider.dart';
import 'features/customers/presentation/providers/customers_provider.dart';
import 'features/dashboard/presentation/providers/dashboard_provider.dart';
import 'features/notifications/presentation/providers/notifications_provider.dart';
import 'features/reports/presentation/providers/reports_provider.dart';
import 'features/services/presentation/providers/services_provider.dart';
import 'features/settings/presentation/providers/business_settings_provider.dart';
import 'features/settings/presentation/providers/settings_provider.dart';
import 'features/setup/presentation/pages/supabase_required_page.dart';
import 'features/sms/presentation/providers/sms_provider.dart';

/// Owns the one app-wide loader and keeps its widget mounted across boot,
/// authentication, the first Supabase sync and initial provider requests.
class AppBootstrap extends StatefulWidget {
  const AppBootstrap({super.key});

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  late final AppLoadingController _loadingController = AppLoadingController();
  Widget? _application;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _loadingController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    _loadingController.show();
    try {
      await SupabaseService.initialize();

      if (!kIsWeb) {
        try {
          await SystemChrome.setPreferredOrientations([
            DeviceOrientation.portraitUp,
            DeviceOrientation.landscapeRight,
          ]);
        } catch (error, stackTrace) {
          debugPrint('Could not set preferred orientations: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      }

      final database = AppDatabase();
      final supabaseClient = SupabaseService.client;
      if (supabaseClient == null) {
        _installApplication(const SupabaseRequiredApp());
        return;
      }

      final tenantScope = SupabaseEmployeeTenantScope(supabaseClient);
      final appointmentRepository =
          SupabaseAppointmentRepository(supabaseClient, tenantScope);
      final customerRepository = SupabaseCustomerRepository(
        supabaseClient,
        SupabaseCustomerTenantScope(supabaseClient),
      );
      final serviceRepository =
          SupabaseServiceCatalogRepository(supabaseClient, tenantScope);
      final smsRepository = SupabaseSmsRepository(supabaseClient, tenantScope);
      final settingsRepository = SupabaseSettingsRepository(supabaseClient);
      final settingsProvider = SettingsProvider(settingsRepository, database);
      final activityRepository =
          SupabaseActivityRepository(supabaseClient, tenantScope);
      final financeRepository =
          SupabaseFinanceRepository(supabaseClient, tenantScope);
      final cloudSync = CloudSyncService(supabaseClient);

      // پیشخوان و گزارش‌ها فقط از مخازن اصلی Supabase مجموعه فعال استفاده می‌کنند.
      final dashboardRepository = SupabaseDashboardRepository(
        client: supabaseClient,
        appointments: appointmentRepository,
        finance: financeRepository,
        scope: tenantScope,
      );
      final reportsRepository = dashboardRepository;
      final authRepository = SupabaseAuthRepository(supabaseClient);

      final application = MultiProvider(
        providers: [
          Provider<AppLoadingController>.value(value: _loadingController),
          Provider<SupabaseRepository>.value(
            value: SupabaseRepository(supabaseClient),
          ),
          Provider<SupabaseAuthRepository>.value(value: authRepository),
          ChangeNotifierProvider<AppDatabase>.value(value: database),
          Provider<AppointmentRepository>.value(value: appointmentRepository),
          Provider<CustomerRepository>.value(value: customerRepository),
          Provider<ServiceRepository>.value(value: serviceRepository),
          Provider<SmsRepository>.value(value: smsRepository),
          Provider<SettingsRepository>.value(value: settingsRepository),
          Provider<BusinessSettingsRepository>.value(value: settingsRepository),
          Provider<DashboardRepository>.value(value: dashboardRepository),
          Provider<ActivityRepository>.value(value: activityRepository),
          Provider<CloudSyncService>.value(value: cloudSync),
          Provider<SupabaseFinanceRepository>.value(value: financeRepository),
          ChangeNotifierProvider<SettingsProvider>.value(
            value: settingsProvider,
          ),
          ChangeNotifierProvider(
            create: (_) => BusinessSettingsProvider(settingsRepository),
          ),
          ChangeNotifierProvider(
            create: (_) => DashboardProvider(
              dashboardRepository,
              database,
              appointmentRepository: appointmentRepository,
            ),
          ),
          ChangeNotifierProvider(
            create: (_) => AppointmentsProvider(appointmentRepository, database),
          ),
          ChangeNotifierProvider(
            create: (_) => CalendarProvider(
              appointmentRepository,
              serviceRepository,
              settingsProvider,
              database,
            ),
          ),
          ChangeNotifierProvider(
            create: (_) => CustomersProvider(customerRepository, database),
          ),
          ChangeNotifierProvider(
            create: (_) => ServicesProvider(serviceRepository, database),
          ),
          ChangeNotifierProvider(
            create: (_) => SmsProvider(smsRepository, database),
          ),
          ChangeNotifierProvider(
            create: (_) =>
                NotificationsProvider(database, supabaseClient, tenantScope),
          ),
          ChangeNotifierProvider(
            create: (_) => ReportsProvider(reportsRepository, database),
          ),
          ChangeNotifierProvider(
            create: (_) => ActivityProvider(activityRepository, database),
          ),
        ],
        child: const DateTimeApp(),
      );

      _installApplication(application);
    } catch (error, stackTrace) {
      debugPrint('[DateTime][Bootstrap] initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() => _hasError = true);
      _loadingController.hide();
    }
  }

  void _installApplication(Widget application) {
    if (!mounted) return;
    setState(() {
      _application = application;
      _hasError = false;
    });
    // For signed-out / unconfigured states there is no initial account sync.
    if (application is SupabaseRequiredApp) {
      _loadingController.hide();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Vazirmatn',
        scaffoldBackgroundColor: const Color(0xFF261D38),
      ),
      home: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: _hasError
                ? _BootstrapErrorPage(onRetry: _initialize)
                : (_application ?? const ColoredBox(color: Color(0xFF261D38))),
          ),
          Positioned.fill(
            child: ValueListenableBuilder<bool>(
              valueListenable: _loadingController.isVisible,
              child: const ColoredBox(
                color: Color(0xFF261D38),
                child: SafeArea(
                  child: AppLoadingView(
                    message: 'در حال دریافت اطلاعات مجموعه',
                  ),
                ),
              ),
              builder: (context, visible, child) => AnimatedOpacity(
                opacity: visible ? 1 : 0,
                duration: const Duration(milliseconds: 520),
                curve: Curves.easeOutCubic,
                child: IgnorePointer(
                  ignoring: !visible,
                  child: TickerMode(
                    enabled: visible,
                    child: child!,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BootstrapErrorPage extends StatelessWidget {
  const _BootstrapErrorPage({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF261D38),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 42,
                color: Color(0xFF8A746A),
              ),
              const SizedBox(height: 14),
              const Text(
                'دریافت اطلاعات مجموعه ناموفق بود',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: onRetry,
                child: const Text('تلاش مجدد'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
