import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/mock/app_database.dart';
import '../../data/models/appointment.dart';
import '../../data/models/business_finance.dart';
import '../../data/models/employee.dart';
import '../../data/models/employee_finance.dart';
import '../../data/repositories/supabase_activity_repository.dart';
import '../../data/repositories/supabase_appointment_repository.dart';
import '../../data/repositories/supabase_customer_repository.dart';
import '../../data/repositories/supabase_employee_repository.dart';
import '../../data/repositories/supabase_finance_repository.dart';
import '../../data/repositories/supabase_service_catalog_repository.dart';
import '../../data/repositories/supabase_settings_repository.dart';
import '../../data/repositories/supabase_sms_repository.dart';

/// همگام‌سازی داده واقعی Supabase با حافظه محلی (خواندنی برای پیشخوان،
/// گزارش‌ها، پیامک و فعالیت‌ها) به‌همراه اشتراک Realtime.
///
/// - بعد از ورود مالک، یک بار Sync کامل انجام می‌شود.
/// - هر تغییر جدول‌های کلیدی در سرور، Sync را با Debounce دوباره اجرا می‌کند.
/// - در خروج از حساب، حافظه محلی پاک می‌شود تا داده مستأجر قبلی باقی نماند.
class CloudSyncService {
  CloudSyncService(this._client) : _scope = SupabaseEmployeeTenantScope(_client);

  static CloudSyncService? instance;

  final SupabaseClient _client;
  final SupabaseEmployeeTenantScope _scope;

  late final SupabaseAppointmentRepository _appointments =
      SupabaseAppointmentRepository(_client, _scope);
  late final SupabaseCustomerRepository _customers =
      SupabaseCustomerRepository(_client, SupabaseCustomerTenantScope(_client));
  late final SupabaseServiceCatalogRepository _services =
      SupabaseServiceCatalogRepository(_client, _scope);
  late final SupabaseEmployeeRepository _employees =
      SupabaseEmployeeRepository(_client, _scope);
  late final SupabaseSettingsRepository _settings = SupabaseSettingsRepository(_client);
  late final SupabaseFinanceRepository _finance = SupabaseFinanceRepository(_client, _scope);
  late final SupabaseActivityRepository _activity = SupabaseActivityRepository(_client, _scope);
  late final SupabaseSmsRepository _sms = SupabaseSmsRepository(_client, _scope);

  AppDatabase? _db;
  RealtimeChannel? _channel;
  RealtimeChannel? _publicBookingChannel;
  Timer? _debounce;
  Timer? _retry;
  bool _syncing = false;
  bool _pending = false;
  bool _started = false;
  bool _fullResync = true;
  int _retrySeconds = 5;
  String? lastError;
  final Set<String> _dirtyTables = {};

  static const _appointmentTables = {'appointments', 'appointment_services', 'appointment_receipts'};
  static const _financeTables = {'appointment_payments', 'business_expenses'};
  static const _settingsTables = {'business_settings', 'employee_working_hours', 'business_holidays'};

  static const _tables = [
    'appointments',
    'appointment_services',
    'customers',
    'services',
    'employee_working_hours',
    'business_holidays',
    'business_settings',
    'business_activity_events',
    'appointment_payments',
    'business_expenses',
    'sms_messages',
    'sms_templates',
  ];

  Future<void> start(AppDatabase db) async {
    _db = db;
    if (_started) {
      await syncNow();
      return;
    }
    _started = true;
    _fullResync = true;
    instance = this;
    await syncNow();
    _subscribe();
  }

  void stop({bool clear = true}) {
    _debounce?.cancel();
    _retry?.cancel();
    _channel?.unsubscribe();
    _channel = null;
    _publicBookingChannel?.unsubscribe();
    _publicBookingChannel = null;
    _started = false;
    if (clear) _db?.replaceCloudState(clear: true);
  }

  /// درخواست Sync فوری (مثلاً بعد از یک عملیات مالی).
  void requestSync() {
    _fullResync = true;
    _schedule();
  }

  void _schedule({Duration delay = const Duration(milliseconds: 700), String? table}) {
    if (table != null) _dirtyTables.add(table);
    _debounce?.cancel();
    _debounce = Timer(delay, syncNow);
  }

  Future<void> syncNow() async {
    final db = _db;
    if (db == null) return;
    if (_syncing) {
      _pending = true;
      return;
    }
    _syncing = true;
    final dirty = Set<String>.from(_dirtyTables);
    _dirtyTables.clear();
    final full = _fullResync || dirty.isEmpty;
    try {
      // فقط بخش‌هایی که تغییر کرده‌اند دوباره خوانده می‌شوند (بهینه‌سازی).
      final refreshAppointments = full || dirty.any(_appointmentTables.contains);
      final refreshCustomers = full || dirty.contains('customers');
      final refreshServices = full || dirty.contains('services');
      final refreshEmployees = full || dirty.contains('employees');
      final refreshFinance = full || dirty.any(_financeTables.contains);
      final refreshSettings = full || dirty.any(_settingsTables.contains);
      final refreshActivity = full || dirty.contains('business_activity_events');
      final refreshSms = full || dirty.contains('sms_messages') || dirty.contains('sms_templates');

      final customers = refreshCustomers ? await _customers.fetchAll() : null;
      final services = refreshServices ? await _services.fetchServices() : null;
      final employees = (refreshEmployees || refreshAppointments) ? await _employees.fetchEmployees() : null;
      final appointments = refreshAppointments ? await _appointments.fetchAll() : null;
      final payments = (refreshFinance || refreshAppointments) ? await _finance.fetchPayments() : null;
      final expenses = refreshFinance ? await _finance.fetchExpenses() : null;
      final activity = refreshActivity ? await _activity.fetchLogs(limit: 300) : null;
      final smsPage = refreshSms ? await _sms.fetchMessages(pageSize: 200) : null;
      final templates = refreshSms ? await _sms.fetchTemplates() : null;
      final settings = refreshSettings ? await _settings.fetchSettings() : null;

      final currentAppointments = appointments ?? db.appointments;
      final currentPayments = payments ?? db.appointmentPayments;
      final currentEmployees = employees ?? db.employees;
      db.replaceCloudState(
        customers: customers,
        services: services,
        serviceCategories: services == null
            ? null
            : (services.map((service) => service.category).toSet().toList()..sort()),
        appointments: appointments,
        employees: employees,
        appointmentPayments: payments,
        businessExpenses: expenses,
        activityLogs: activity,
        smsMessages: smsPage?.items,
        smsTemplates: templates,
        financeEntries: (refreshFinance || refreshAppointments)
            ? _synthesizeFinanceEntries(
                appointments: currentAppointments,
                payments: currentPayments,
                employees: currentEmployees,
              )
            : null,
        settings: settings,
      );
      _fullResync = false;
      lastError = null;
      _retrySeconds = 5;
    } catch (error, stackTrace) {
      lastError = error.toString();
      _fullResync = true;
      debugPrint('[DateTime][CloudSync] sync failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _retry?.cancel();
      _retry = Timer(Duration(seconds: _retrySeconds), () {
        _retrySeconds = (_retrySeconds * 2).clamp(5, 60);
        syncNow();
      });
    } finally {
      _syncing = false;
      if (_pending) {
        _pending = false;
        _schedule(delay: Duration.zero);
      }
    }
  }

  void _subscribe() {
    var channel = _client.channel('datetime-cloud-sync');
    for (final table in _tables) {
      channel = channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => _schedule(table: table),
      );
    }
    _channel = channel.subscribe();

    // Receipt rows have a scoped SELECT RLS policy but are intentionally not
    // in the Supabase Postgres Changes publication. The existing public
    // booking broadcast carries only the changed table name and timestamp.
    _publicBookingChannel = _client
        .channel('public-booking:updates')
        .onBroadcast(
          event: 'data_changed',
          callback: (payload) {
            if (payload['table']?.toString() == 'appointment_receipts') {
              _schedule(table: 'appointment_receipts');
            }
          },
        )
        .subscribe();
  }

  /// ساخت اسناد مالی تجمیعی از رسیدها برای پیشخوان/گزارش‌ها.
  /// مالک آرایشگاه تنها ارائه‌دهنده است؛ سهم پرسنل صفر است.
  static List<EmployeeFinanceEntry> _synthesizeFinanceEntries({
    required List<Appointment> appointments,
    required List<AppointmentPayment> payments,
    required List<Employee> employees,
  }) {
    final ownerId = employees.isEmpty ? '' : employees.first.id;
    final byId = {for (final appointment in appointments) appointment.id: appointment};
    final entries = <EmployeeFinanceEntry>[];
    for (final payment in payments) {
      final appointment = byId[payment.appointmentId];
      if (appointment == null) continue;
      final isRefund = payment.type == BusinessPaymentType.refund;
      final signed = payment.signedAmount;
      final gross = isRefund ? -appointment.price.round() : appointment.price.round();
      entries.add(EmployeeFinanceEntry(
        id: 'pay-${payment.id}',
        employeeId: ownerId,
        appointmentId: payment.appointmentId,
        serviceId: appointment.serviceIds.isEmpty ? '' : appointment.serviceIds.first,
        createdAt: payment.createdAt,
        type: isRefund ? FinanceEntryType.refund : FinanceEntryType.commission,
        methodSnapshot: payment.method.name,
        basisSnapshot: 'afterDiscount',
        grossAmount: gross,
        discountAmount: gross - signed,
        receivedAmount: signed,
        calculationBase: signed,
        rateBps: 0,
        fixedAmount: 0,
        commissionAmount: 0,
        companyShare: signed,
      ));
    }
    return entries;
  }
}
