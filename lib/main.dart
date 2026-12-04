import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/config/runtime_tenant_config.dart';
import 'core/services/cloud_sync_service.dart';
import 'core/services/supabase_service.dart';
import 'data/repositories/supabase_auth_repository.dart';
import 'data/repositories/supabase_repository.dart';
import 'features/booking/data/repositories/public_booking_repository.dart';
import 'features/setup/presentation/pages/supabase_required_page.dart';

import 'app/app.dart';
import 'data/mock/app_database.dart';
import 'data/repositories/activity_repository.dart';
import 'data/repositories/appointment_repository.dart';
import 'data/repositories/customer_repository.dart';
import 'data/repositories/supabase_customer_repository.dart';
import 'data/repositories/supabase_appointment_repository.dart';
import 'data/repositories/supabase_service_catalog_repository.dart';
import 'data/repositories/dashboard_repository.dart';
import 'data/repositories/service_repository.dart';
import 'data/repositories/supabase_employee_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/business_settings_repository.dart';
import 'data/repositories/supabase_settings_repository.dart';
import 'data/repositories/sms_repository.dart';
import 'data/repositories/supabase_activity_repository.dart';
import 'data/repositories/supabase_finance_repository.dart';
import 'data/repositories/supabase_dashboard_repository.dart';
import 'data/repositories/supabase_backup_repository.dart';
import 'data/repositories/supabase_sms_repository.dart';
import 'features/activity_logs/presentation/providers/activity_provider.dart';
import 'features/appointments/presentation/providers/appointments_provider.dart';
import 'features/booking/presentation/providers/booking_provider.dart';
import 'features/calendar/presentation/providers/calendar_provider.dart';
import 'features/customers/presentation/providers/customers_provider.dart';
import 'features/dashboard/presentation/providers/dashboard_provider.dart';
import 'features/reports/presentation/providers/reports_provider.dart';
import 'features/services/presentation/providers/services_provider.dart';
import 'features/settings/presentation/providers/settings_provider.dart';
import 'features/settings/presentation/providers/business_settings_provider.dart';
import 'features/backup/presentation/providers/backup_provider.dart';
import 'features/notifications/presentation/providers/notifications_provider.dart';
import 'features/sms/presentation/providers/sms_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Keep the fallback error UI safe even when the failure happens before
  // MaterialApp has installed Directionality. This prevents error-widget
  // failures from recursively producing more errors on Flutter Web.
  ErrorWidget.builder = (details) => Directionality(
        textDirection: TextDirection.rtl,
        child: ColoredBox(
          color: const Color(0xFF0A1227),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                kDebugMode
                    ? 'خطا در نمایش این بخش\\n${details.exceptionAsString()}'
                    : 'خطایی در نمایش این بخش رخ داد.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFFF6B6B), fontSize: 14),
              ),
            ),
          ),
        ),
      );

  FlutterError.onError = (details) {
    FlutterError.dumpErrorToConsole(details);
    debugPrint('[DateTime][FlutterError] ${details.exceptionAsString()}');
    if (details.stack != null) {
      debugPrintStack(stackTrace: details.stack);
    }
  };

  // Supabase is opt-in and initialized locally only. No network request is
  // required for startup; if configuration or local session restoration fails,
  // the setup screen is shown instead of any local demo data.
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

  // داده واقعی فقط از Supabase خوانده می‌شود؛ بدون پیکربندی، صفحه راه‌اندازی
  // نمایش داده می‌شود و هیچ داده نمایشی ساخته نمی‌شود.
  final database = AppDatabase();
  final supabaseClient = SupabaseService.client;
  if (supabaseClient == null) {
    runApp(const SupabaseRequiredApp());
    return;
  }

  final tenantScope = SupabaseEmployeeTenantScope(supabaseClient);
  final appointmentRepository = SupabaseAppointmentRepository(supabaseClient, tenantScope);
  final customerRepository = SupabaseCustomerRepository(
    supabaseClient,
    SupabaseCustomerTenantScope(supabaseClient),
  );
  final serviceRepository = SupabaseServiceCatalogRepository(supabaseClient, tenantScope);
  final smsRepository = SupabaseSmsRepository(supabaseClient, tenantScope);
  final settingsRepository = SupabaseSettingsRepository(supabaseClient);
  final settingsProvider = SettingsProvider(settingsRepository, database);
  final activityRepository = SupabaseActivityRepository(supabaseClient, tenantScope);
  final financeRepository = SupabaseFinanceRepository(supabaseClient, tenantScope);
  final backupRepository = SupabaseBackupRepository(supabaseClient, tenantScope);
  final cloudSync = CloudSyncService(supabaseClient);
  final publicBookingRepository = SupabasePublicBookingRepository(
    supabaseClient,
    RuntimeTenantConfig.current,
  );
  // پیشخوان فقط از جداول Supabase مجموعه فعال می‌خواند؛ دیتابیس محلی منبع آمار نیست.
  final dashboardRepository = SupabaseDashboardRepository(
    client: supabaseClient,
    appointments: appointmentRepository,
    finance: financeRepository,
    businessId: await tenantScope.businessId,
  );
  // گزارش‌ها نیز از همان مخزن Supabase و داده‌های اصلی مجموعه استفاده می‌کنند.
  final reportsRepository = dashboardRepository;

  runApp(
    MultiProvider(
      providers: [
        Provider<SupabaseRepository>.value(value: SupabaseRepository(supabaseClient)),
        Provider<SupabaseAuthRepository>.value(value: SupabaseAuthRepository(supabaseClient)),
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
        Provider<SupabaseBackupRepository>.value(value: backupRepository),
        ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
        ChangeNotifierProvider(create: (_) => BusinessSettingsProvider(settingsRepository)),
        ChangeNotifierProvider(create: (_) => DashboardProvider(dashboardRepository, database, appointmentRepository: appointmentRepository)),
        ChangeNotifierProvider(create: (_) => AppointmentsProvider(appointmentRepository, database)),
        ChangeNotifierProvider(
          create: (_) => CalendarProvider(appointmentRepository, serviceRepository, settingsProvider, database),
        ),
        ChangeNotifierProvider(create: (_) => CustomersProvider(customerRepository, database)),
        ChangeNotifierProvider(create: (_) => ServicesProvider(serviceRepository, database)),
        ChangeNotifierProvider(create: (_) => SmsProvider(smsRepository, database)),
        ChangeNotifierProvider(create: (_) => NotificationsProvider(database, supabaseClient, tenantScope)),
        ChangeNotifierProvider(create: (_) => BackupProvider(backupRepository)..load()),
        ChangeNotifierProvider(create: (_) => ReportsProvider(reportsRepository, database)),
        ChangeNotifierProvider(create: (_) => ActivityProvider(activityRepository, database)),
        ChangeNotifierProvider(
          create: (_) => BookingProvider(
            appointmentRepository,
            serviceRepository,
            customerRepository,
            database,
            publicBooking: publicBookingRepository,
          ),
        ),
      ],
      child: const DateTimeApp(),
    ),
  );
}
