import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/utils/jalali.dart';
import '../models/appointment.dart';
import '../models/dashboard_stats.dart';
import '../models/business_finance.dart';
import '../models/enums.dart';
import '../models/report_analytics.dart';
import 'dashboard_repository.dart';
import 'supabase_appointment_repository.dart';
import 'supabase_finance_repository.dart';

/// Dashboard read model. Every displayed metric is fetched from the active
/// Supabase tenant; AppDatabase is deliberately not consulted.
class SupabaseDashboardRepository implements DashboardRepository {
  SupabaseDashboardRepository({
    required SupabaseClient client,
    required SupabaseAppointmentRepository appointments,
    required SupabaseFinanceRepository finance,
    required this.businessId,
  })  : _client = client,
        _appointments = appointments,
        _finance = finance;

  final SupabaseClient _client;
  final SupabaseAppointmentRepository _appointments;
  final SupabaseFinanceRepository _finance;
  final String businessId;

  Future<List<Appointment>> _allAppointments() => _appointments.fetchAll();

  bool _inRange(DateTime value, DateTime from, DateTime to) =>
      !value.isBefore(from) && value.isBefore(to);

  Future<int> _customerCount() async {
    final response = await _client
        .from('customers')
        .select('id')
        .eq('business_id', businessId)
        .eq('is_active', true)
        .count(CountOption.exact);
    return response.count;
  }

  Future<int> _netReceipts(DateTime from, DateTime to) async {
    final payments = await _finance.fetchPayments();
    return payments
        .where((p) => _inRange(p.createdAt, from, to))
        .fold<int>(0, (sum, p) => sum + p.signedAmount);
  }

  Future<int> _postedExpenses(DateTime from, DateTime to) async {
    final expenses = await _finance.fetchExpenses();
    return expenses
        .where((e) => e.status == BusinessExpenseStatus.posted &&
            _inRange(e.createdAt, from, to))
        .fold<int>(0, (sum, e) => sum + e.amount);
  }

  @override
  Future<DashboardStats> fetchStats({StatsPeriod period = StatsPeriod.weekly}) async {
    final now = DateTime.now();
    final today = JalaliDate.today();
    final weekStart = today.addDays(-today.weekday);
    final monthStart = JalaliDate(today.year, today.month, 1);
    final start = switch (period) {
      StatsPeriod.daily => today,
      StatsPeriod.weekly => weekStart,
      StatsPeriod.monthly => monthStart,
    };
    final end = switch (period) {
      StatsPeriod.daily => today.addDays(1),
      StatsPeriod.weekly => weekStart.addDays(7),
      StatsPeriod.monthly => monthStart.addMonths(1),
    };
    final from = start.toDateTime();
    final until = end.toDateTime();
    final appointments = await _allAppointments();
    final inPeriod = appointments.where((a) => _inRange(a.startAt, from, until)).toList();
    final payments = await _finance.fetchPayments();
    final periodRevenue = payments
        .where((p) => _inRange(p.createdAt, from, until))
        .fold<int>(0, (sum, p) => sum + p.signedAmount);
    final monthFrom = monthStart.toDateTime();
    final monthTo = monthStart.addMonths(1).toDateTime();
    final monthRevenue = payments
        .where((p) => _inRange(p.createdAt, monthFrom, monthTo))
        .fold<int>(0, (sum, p) => sum + p.signedAmount);

    final performance = <WeekdayPerformance>[];
    final slots = period == StatsPeriod.daily ? 4 : (period == StatsPeriod.weekly ? 28 : 120);
    final bucketCount = period == StatsPeriod.daily ? 24 : (period == StatsPeriod.weekly ? 7 : end.day == 1 ? 12 : 1);
    if (period == StatsPeriod.daily) {
      for (var hour = 0; hour < 24; hour++) {
        final bucketStart = from.add(Duration(hours: hour));
        final bucketEnd = bucketStart.add(const Duration(hours: 1));
        final items = appointments.where((a) => _inRange(a.startAt, bucketStart, bucketEnd) && a.status != AppointmentStatus.cancelled).toList();
        final amount = payments.where((p) => _inRange(p.createdAt, bucketStart, bucketEnd)).fold<int>(0, (s, p) => s + p.signedAmount);
        performance.add(WeekdayPerformance(label: '${hour.toString().padLeft(2, '0')}:00', percent: (items.length / slots * 100).clamp(0, 100).round(), count: items.length, revenue: amount, dateIso: bucketStart.toIso8601String()));
      }
    } else if (period == StatsPeriod.weekly) {
      for (var i = 0; i < 7; i++) {
        final date = weekStart.addDays(i);
        final a = date.toDateTime();
        final b = date.addDays(1).toDateTime();
        final items = appointments.where((item) => _inRange(item.startAt, a, b) && item.status != AppointmentStatus.cancelled).toList();
        final amount = payments.where((p) => _inRange(p.createdAt, a, b)).fold<int>(0, (s, p) => s + p.signedAmount);
        performance.add(WeekdayPerformance(label: date.weekdayName, percent: (items.length / 4 * 100).clamp(0, 100).round(), count: items.length, revenue: amount, dateIso: date.iso));
      }
    } else {
      for (var i = 0; i < 12; i++) {
        final date = JalaliDate(today.year, i + 1, 1);
        final next = date.addMonths(1);
        final a = date.toDateTime();
        final b = next.toDateTime();
        final items = appointments.where((item) => _inRange(item.startAt, a, b) && item.status != AppointmentStatus.cancelled).toList();
        final amount = payments.where((p) => _inRange(p.createdAt, a, b)).fold<int>(0, (s, p) => s + p.signedAmount);
        performance.add(WeekdayPerformance(label: date.monthName, percent: (items.length / 120 * 100).clamp(0, 100).round(), count: items.length, revenue: amount, dateIso: date.iso));
      }
    }
    if (performance.isNotEmpty) {
      final peakIndex = performance.indexWhere((p) => p.count == performance.map((x) => x.count).reduce((a, b) => a > b ? a : b));
      final p = performance[peakIndex];
      performance[peakIndex] = WeekdayPerformance(label: p.label, percent: p.percent, count: p.count, revenue: p.revenue, dateIso: p.dateIso, isPeak: true);
    }
    final statusCounts = <String, int>{
      for (final status in AppointmentStatus.values)
        status.label: inPeriod.where((a) => a.status == status).length,
    };
    final todayStart = today.toDateTime();
    final tomorrow = today.addDays(1).toDateTime();
    return DashboardStats(
      totalAppointments: inPeriod.length,
      todayAppointments: appointments.where((a) => _inRange(a.startAt, todayStart, tomorrow) && a.status != AppointmentStatus.cancelled).length,
      upcomingAppointments: appointments.where((a) => a.status.isActive && a.startAt.isAfter(now)).length,
      completedAppointments: inPeriod.where((a) => a.status == AppointmentStatus.completed).length,
      cancelledAppointments: inPeriod.where((a) => a.status == AppointmentStatus.cancelled || a.status == AppointmentStatus.noShow).length,
      totalRevenue: periodRevenue,
      monthRevenue: monthRevenue,
      totalCustomers: await _customerCount(),
      activeEmployees: 1,
      weeklyTrend: performance,
      weekdayPerformance: performance,
      statusBreakdown: statusCounts,
    );
  }

  @override
  Future<List<Appointment>> fetchUpcoming({int limit = 4}) async {
    final now = DateTime.now();
    final rows = (await _allAppointments())
        .where((a) => a.status.isActive && a.startAt.isAfter(now))
        .toList()
      ..sort((a, b) => a.startAt.compareTo(b.startAt));
    return rows.take(limit).toList(growable: false);
  }

  @override
  Future<List<RevenuePoint>> fetchRevenueSeries({int months = 6}) async {
    final today = JalaliDate.today();
    final payments = await _finance.fetchPayments();
    final result = <RevenuePoint>[];
    for (var i = months - 1; i >= 0; i--) {
      final month = JalaliDate(today.year, today.month, 1).addMonths(-i);
      final next = month.addMonths(1);
      final from = month.toDateTime();
      final to = next.toDateTime();
      final revenue = payments.where((p) => _inRange(p.createdAt, from, to)).fold<int>(0, (s, p) => s + p.signedAmount);
      final appointments = (await _allAppointments()).where((a) => _inRange(a.startAt, from, to)).length;
      result.add(RevenuePoint(label: month.monthName, value: revenue, secondary: appointments));
    }
    return result;
  }

  @override
  Future<List<RevenuePoint>> fetchServiceRevenue({int limit = 5}) async => const [];

  /// The detailed report insights use the reports module's dedicated analytics
  /// pipeline; never silently fall back to local AppDatabase on the dashboard.
  @override
  Future<ReportAnalytics> fetchReportAnalytics({
    required ReportDateRange range,
    ReportAnalyticsFilter filter = const ReportAnalyticsFilter(),
  }) async {
    throw UnsupportedError('جزئیات تحلیلی در مسیر گزارش‌های مستقل بارگذاری می‌شوند.');
  }
}
