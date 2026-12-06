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
import 'supabase_employee_repository.dart';

/// Dashboard read model. Every displayed metric is fetched from the active
/// Supabase tenant; AppDatabase is deliberately not consulted.
class SupabaseDashboardRepository implements DashboardRepository {
  SupabaseDashboardRepository({
    required SupabaseClient client,
    required SupabaseAppointmentRepository appointments,
    required SupabaseFinanceRepository finance,
    required SupabaseEmployeeTenantScope scope,
  })  : _client = client,
        _appointments = appointments,
        _finance = finance,
        _scope = scope;

  final SupabaseClient _client;
  final SupabaseAppointmentRepository _appointments;
  final SupabaseFinanceRepository _finance;
  final SupabaseEmployeeTenantScope _scope;

  Future<String> get _businessId => _scope.businessId;

  List<Appointment>? _appointmentsCache;
  DateTime? _appointmentsCachedAt;
  Future<List<Appointment>>? _appointmentsInFlight;
  List<AppointmentPayment>? _paymentsCache;
  DateTime? _paymentsCachedAt;
  Future<List<AppointmentPayment>>? _paymentsInFlight;

  Future<List<Appointment>> _allAppointments() async {
    final now = DateTime.now();
    if (_appointmentsCache != null && _appointmentsCachedAt != null &&
        now.difference(_appointmentsCachedAt!) < const Duration(seconds: 8)) {
      return _appointmentsCache!;
    }
    final pending = _appointmentsInFlight;
    if (pending != null) return pending;
    final request = _appointments.fetchAll();
    _appointmentsInFlight = request;
    try {
      final rows = await request;
      _appointmentsCache = List.unmodifiable(rows);
      _appointmentsCachedAt = DateTime.now();
      return _appointmentsCache!;
    } finally {
      _appointmentsInFlight = null;
    }
  }

  Future<List<AppointmentPayment>> _allPayments() async {
    final now = DateTime.now();
    if (_paymentsCache != null && _paymentsCachedAt != null &&
        now.difference(_paymentsCachedAt!) < const Duration(seconds: 8)) {
      return _paymentsCache!;
    }
    final pending = _paymentsInFlight;
    if (pending != null) return pending;
    final request = _finance.fetchPayments();
    _paymentsInFlight = request;
    try {
      final rows = await request;
      _paymentsCache = List.unmodifiable(rows);
      _paymentsCachedAt = DateTime.now();
      return _paymentsCache!;
    } finally {
      _paymentsInFlight = null;
    }
  }

  Future<List<Map<String, dynamic>>> _fetchCustomersPaged(String businessId) async {
    const pageSize = 500;
    var offset = 0;
    final result = <Map<String, dynamic>>[];
    while (true) {
      final rows = await _client.from('customers')
          .select('id,full_name,created_at,is_active')
          .eq('business_id', businessId).eq('is_active', true)
          .order('created_at', ascending: true).order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      result.addAll(rows.map((row) => Map<String, dynamic>.from(row)));
      if (rows.length < pageSize) break;
      offset += pageSize;
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> _fetchExpensesPaged(String businessId) async {
    const pageSize = 500;
    var offset = 0;
    final result = <Map<String, dynamic>>[];
    while (true) {
      final rows = await _client.from('business_expenses')
          .select('id,amount_toman,category,description,source_document_id,status,created_by,created_at,expense_date')
          .eq('business_id', businessId).eq('status', 'posted')
          .order('created_at', ascending: true).order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      result.addAll(rows.map((row) => Map<String, dynamic>.from(row)));
      if (rows.length < pageSize) break;
      offset += pageSize;
    }
    return result;
  }

  bool _inRange(DateTime value, DateTime from, DateTime to) =>
      !value.isBefore(from) && value.isBefore(to);

  Future<int> _customerCount() async {
    final businessId = await _businessId;
    final response = await _client
        .from('customers')
        .select('id')
        .eq('business_id', businessId)
        .eq('is_active', true)
        .count(CountOption.exact);
    return response.count;
  }


  @override
  Future<DashboardStats> fetchStats({StatsPeriod period = StatsPeriod.weekly}) async {
    final now = DateTime.now();
    final today = JalaliDate.today();
    // Jalali weekday is zero-based (Saturday=0); anchor the chart to the current week.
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
    final payments = await _allPayments();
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
    final payments = await _allPayments();
    final result = <RevenuePoint>[];
    final appointments = await _allAppointments();
    for (var i = months - 1; i >= 0; i--) {
      final month = JalaliDate(today.year, today.month, 1).addMonths(-i);
      final next = month.addMonths(1);
      final from = month.toDateTime();
      final to = next.toDateTime();
      final revenue = payments.where((p) => _inRange(p.createdAt, from, to)).fold<int>(0, (s, p) => s + p.signedAmount);
      final appointmentCount = appointments.where((a) => _inRange(a.startAt, from, to)).length;
      result.add(RevenuePoint(label: month.monthName, value: revenue, secondary: appointmentCount));
    }
    return result;
  }

  @override
  Future<List<RevenuePoint>> fetchServiceRevenue({int limit = 5}) async => const [];

  /// All report facts are read from the active Supabase tenant. Charts and
  /// comparisons are derived in memory from these canonical rows.
  @override
  Future<ReportAnalytics> fetchReportAnalytics({
    required ReportDateRange range,
    ReportAnalyticsFilter filter = const ReportAnalyticsFilter(),
  }) async {
    final businessId = await _businessId;
    final allAppointments = await _allAppointments();
    final customers = await _fetchCustomersPaged(businessId);
    final allPayments = await _allPayments();
    final expensesRaw = await _fetchExpensesPaged(businessId);
    final allExpenses = expensesRaw.map((raw) {
      final row = Map<String, dynamic>.from(raw);
      final expenseDate = DateTime.tryParse(row['expense_date']?.toString() ?? '');
      final createdAt = expenseDate == null
          ? DateTime.parse(row['created_at'].toString()).toLocal()
          : DateTime(expenseDate.year, expenseDate.month, expenseDate.day);
      return BusinessExpense(
        id: row['id'].toString(),
        createdAt: createdAt,
        amount: (row['amount_toman'] as num).toInt(),
        category: BusinessExpenseCategory.values.firstWhere(
          (value) => value.name == row['category'],
          orElse: () => BusinessExpenseCategory.other,
        ),
        description: row['description']?.toString() ?? '',
        sourceDocumentId: row['source_document_id']?.toString() ?? '',
        createdBy: row['created_by']?.toString() ?? '',
        status: BusinessExpenseStatus.posted,
      );
    }).toList(growable: false);

    Set<String> categoriesFor(Appointment item) => item.serviceSnapshots
        .map((snapshot) => snapshot['category']?.toString() ?? '')
        .where((value) => value.trim().isNotEmpty)
        .toSet();

    final filteredAppointments = allAppointments
        .where((item) => range.contains(item.startAt) &&
            filter.matches(item, serviceCategories: categoriesFor(item)))
        .toList(growable: false);
    final filteredIds = filteredAppointments.map((item) => item.id).toSet();
    final allById = {for (final item in allAppointments) item.id: item};
    final payments = allPayments.where((payment) {
      if (!range.contains(payment.createdAt)) return false;
      if (filter.paymentMethod != null &&
          payment.method.name != filter.paymentMethod) return false;
      if (filter.isEmpty) return true;
      final appointment = allById[payment.appointmentId];
      return appointment != null && filteredIds.contains(appointment.id);
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final expenses = allExpenses.where((item) => range.contains(item.createdAt)).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final collectedRevenue = payments.fold<int>(0, (sum, item) => sum + item.signedAmount);
    final expenseTotal = expenses.fold<int>(0, (sum, item) => sum + item.amount);
    final completed = filteredAppointments
        .where((item) => item.status == AppointmentStatus.completed)
        .toList(growable: false);
    // Recognized revenue is the final booked price of completed services;
    // cash receipts remain a separate metric and are never double-counted.
    final revenue = completed.fold<num>(0, (sum, item) => sum + item.price);
    final statusCounts = <String, int>{
      for (final status in AppointmentStatus.values)
        status.label: filteredAppointments.where((item) => item.status == status).length,
    };
    final paymentsByMethod = <String, num>{
      for (final method in BusinessPaymentMethod.values)
        method.label: payments.where((item) => item.method == method)
            .fold<int>(0, (sum, item) => sum + item.signedAmount),
    };
    final expensesByCategory = <String, num>{
      for (final category in BusinessExpenseCategory.values)
        category.label: expenses.where((item) => item.category == category)
            .fold<int>(0, (sum, item) => sum + item.amount),
    };

    final periodDays = range.endExclusive.difference(range.start).inDays.clamp(1, 3660).toInt();
    final previousStart = range.start.subtract(Duration(days: periodDays));
    final previousEnd = range.start;
    final previousAppointmentsList = allAppointments.where((item) =>
        _inRange(item.startAt, previousStart, previousEnd) &&
        filter.matches(item, serviceCategories: categoriesFor(item))).toList();
    final previousRevenue = previousAppointmentsList
        .where((item) => item.status == AppointmentStatus.completed)
        .fold<num>(0, (sum, item) => sum + item.price);
    final previousCost = allExpenses.where((item) =>
        _inRange(item.createdAt, previousStart, previousEnd))
        .fold<int>(0, (sum, item) => sum + item.amount);
    final previousAppointments = previousAppointmentsList.length;

    // Daily buckets for short ranges, Jalali-month buckets for longer ranges.
    final daily = periodDays <= 31;
    final bucketStarts = <DateTime>[];
    if (daily) {
      var cursor = DateTime(range.start.year, range.start.month, range.start.day);
      while (cursor.isBefore(range.endExclusive)) {
        bucketStarts.add(cursor);
        cursor = cursor.add(const Duration(days: 1));
      }
    } else {
      var cursorJ = JalaliDate.fromDateTime(range.start);
      cursorJ = JalaliDate(cursorJ.year, cursorJ.month, 1);
      while (cursorJ.toDateTime().isBefore(range.endExclusive)) {
        bucketStarts.add(cursorJ.toDateTime());
        cursorJ = cursorJ.addMonths(1);
      }
    }
    final trend = <ReportTrendPoint>[];
    final newCustomerTrend = <ReportTrendPoint>[];
    for (final bucket in bucketStarts) {
      final next = daily
          ? bucket.add(const Duration(days: 1))
          : JalaliDate.fromDateTime(bucket).addMonths(1).toDateTime();
      final bucketRevenue = filteredAppointments.where((item) =>
          item.status == AppointmentStatus.completed &&
          _inRange(item.startAt, bucket, next))
          .fold<num>(0, (sum, item) => sum + item.price);
      final bucketCost = expenses.where((item) =>
          _inRange(item.createdAt, bucket, next))
          .fold<int>(0, (sum, item) => sum + item.amount);
      final bucketAppointments = filteredAppointments.where((item) =>
          _inRange(item.startAt, bucket, next)).length;
      final j = JalaliDate.fromDateTime(bucket);
      trend.add(ReportTrendPoint(
        label: daily ? j.short : j.monthName,
        start: bucket,
        revenue: bucketRevenue,
        cost: bucketCost,
        appointments: bucketAppointments,
      ));
    }

    // Allocate each completed appointment's recognized revenue to its
    // immutable service snapshots by their booked price weights.
    final serviceTotals = <String, ({
      String name, num revenue, int count, num priceTotal,
      num directCostTotal, int knownCosts, Map<DateTime, num> trendRevenue,
      Map<DateTime, int> trendCounts,
    })>{};
    final revenueByCategory = <String, num>{};
    for (final appointment in completed) {
      final snapshots = appointment.serviceSnapshots;
      if (snapshots.isEmpty) continue;
      final totalWeight = snapshots.fold<num>(0, (sum, item) =>
          sum + ((item['price'] as num?) ?? 0));
      final appointmentRevenue = appointment.price;
      var allocated = 0.0;
      for (var index = 0; index < snapshots.length; index++) {
        final snapshot = snapshots[index];
        final serviceId = snapshot['service_id']?.toString() ?? '';
        final name = snapshot['title']?.toString() ??
            snapshot['title_snapshot']?.toString() ?? 'خدمت';
        final category = snapshot['category']?.toString() ?? 'بدون دسته‌بندی';
        final price = (snapshot['price'] as num?) ?? 0;
        final directCost = snapshot['direct_cost'] as num?;
        final share = index == snapshots.length - 1
            ? appointmentRevenue - allocated
            : (totalWeight == 0
                ? appointmentRevenue / snapshots.length
                : appointmentRevenue * price / totalWeight);
        allocated += share;
        revenueByCategory[category] = (revenueByCategory[category] ?? 0) + share;
        final key = serviceId.isEmpty ? 'legacy:$name' : serviceId;
        final old = serviceTotals[key];
        final bucket = daily
            ? DateTime(appointment.startAt.year, appointment.startAt.month, appointment.startAt.day)
            : JalaliDate(
                appointment.jalali.year, appointment.jalali.month, 1).toDateTime();
        final trendRevenue = old?.trendRevenue ?? <DateTime, num>{};
        final trendCounts = old?.trendCounts ?? <DateTime, int>{};
        trendRevenue[bucket] = (trendRevenue[bucket] ?? 0) + share;
        trendCounts[bucket] = (trendCounts[bucket] ?? 0) + 1;
        serviceTotals[key] = (
          name: name,
          revenue: (old?.revenue ?? 0) + share,
          count: (old?.count ?? 0) + 1,
          priceTotal: (old?.priceTotal ?? 0) + price,
          directCostTotal: (old?.directCostTotal ?? 0) + (directCost ?? 0),
          knownCosts: (old?.knownCosts ?? 0) + (directCost == null ? 0 : 1),
          trendRevenue: trendRevenue,
          trendCounts: trendCounts,
        );
      }
    }
    final serviceMetrics = serviceTotals.entries.map((entry) {
      final item = entry.value;
      final directCost = item.knownCosts == item.count ? item.directCostTotal : null;
      final profit = directCost == null ? null : item.revenue - directCost;
      final points = item.trendRevenue.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      return ReportServiceMetric(
        serviceId: entry.key.startsWith('legacy:') ? '' : entry.key,
        name: item.name,
        revenue: item.revenue,
        count: item.count,
        averagePrice: item.count == 0 ? 0 : item.priceTotal / item.count,
        directCost: directCost,
        profit: profit,
        marginPercent: profit == null || item.revenue == 0 ? null : profit * 100 / item.revenue,
        trend: points.map((point) => ReportTrendPoint(
          label: daily
              ? JalaliDate.fromDateTime(point.key).short
              : JalaliDate.fromDateTime(point.key).monthName,
          start: point.key,
          revenue: point.value,
          cost: 0,
          appointments: item.trendCounts[point.key] ?? 0,
        )).toList(growable: false),
      );
    }).toList()
      ..sort((a, b) => b.revenue.compareTo(a.revenue));

    final customerVisits = <String, List<Appointment>>{};
    for (final appointment in allAppointments) {
      customerVisits.putIfAbsent(appointment.customerId, () => []).add(appointment);
    }
    final customerNames = <String, String>{
      for (final raw in customers) raw['id'].toString(): raw['full_name']?.toString() ?? 'مشتری',
    };
    final customerMetrics = <ReportCustomerMetric>[];
    final now = DateTime.now();
    for (final raw in customers) {
      final id = raw['id'].toString();
      final lifetimeVisits = (customerVisits[id] ?? <Appointment>[])
          .where((item) => item.status == AppointmentStatus.completed)
          .toList()
        ..sort((a, b) => a.startAt.compareTo(b.startAt));
      final periodVisits = completed.where((item) => item.customerId == id).toList();
      final firstVisit = lifetimeVisits.isEmpty ? null : lifetimeVisits.first.startAt;
      final lastVisit = lifetimeVisits.isEmpty ? null : lifetimeVisits.last.startAt;
      final createdAt = DateTime.tryParse(raw['created_at']?.toString() ?? '')?.toLocal();
      final firstOrCreated = firstVisit ?? createdAt;
      final isNew = firstVisit != null
          ? range.contains(firstVisit)
          : createdAt != null && range.contains(createdAt);
      final daysSinceVisit = lastVisit != null
          ? now.difference(lastVisit).inDays
          : createdAt == null ? 99999 : now.difference(createdAt).inDays;
      final spend = allPayments.where((item) => item.customerId == id)
          .fold<int>(0, (sum, item) => sum + item.signedAmount);
      final gaps = <int>[];
      for (var i = 1; i < lifetimeVisits.length; i++) {
        gaps.add(lifetimeVisits[i].startAt.difference(lifetimeVisits[i - 1].startAt).inDays.abs());
      }
      final averageGap = gaps.isEmpty ? null :
          gaps.fold<int>(0, (sum, value) => sum + value) / gaps.length;
      customerMetrics.add(ReportCustomerMetric(
        customerId: id,
        name: customerNames[id] ?? 'مشتری',
        visits: periodVisits.length,
        lifetimeVisits: lifetimeVisits.length,
        repeatVisits: lifetimeVisits.length > 1 ? lifetimeVisits.length - 1 : 0,
        totalSpent: spend,
        averageSpend: lifetimeVisits.isEmpty ? 0 : spend / lifetimeVisits.length,
        firstVisitAt: firstOrCreated,
        lastVisitAt: lastVisit,
        averageGapDays: averageGap,
        isNew: isNew,
        isLoyal: lifetimeVisits.length >= 4,
        isInactive: daysSinceVisit >= 90,
        isAtRisk: daysSinceVisit >= 60 && daysSinceVisit < 90,
      ));
    }
    final activePeriodCustomers = customerMetrics.where((item) => item.visits > 0).toList();
    final repeatPeriodCustomers = activePeriodCustomers.where((item) => item.visits >= 2).length;
    final repeatCustomerRate = activePeriodCustomers.isEmpty
        ? 0.0
        : repeatPeriodCustomers * 100 / activePeriodCustomers.length;
    final newCustomers = customerMetrics.where((item) => item.isNew).length;
    final oldCustomers = activePeriodCustomers.where((item) => !item.isNew).length;
    final loyalCustomers = customerMetrics.where((item) => item.isLoyal).length;
    final inactiveCustomers = customerMetrics.where((item) => item.isInactive).length;
    final atRiskCustomers = customerMetrics.where((item) => item.isAtRisk).length;

    final newCustomerCounts = <DateTime, int>{};
    for (final customer in customerMetrics.where((item) => item.isNew)) {
      final firstVisit = customer.firstVisitAt;
      if (firstVisit == null || !range.contains(firstVisit)) continue;
      final bucket = daily
          ? DateTime(firstVisit.year, firstVisit.month, firstVisit.day)
          : JalaliDate(
              JalaliDate.fromDateTime(firstVisit).year,
              JalaliDate.fromDateTime(firstVisit).month,
              1,
            ).toDateTime();
      newCustomerCounts[bucket] = (newCustomerCounts[bucket] ?? 0) + 1;
    }
    final sortedNewCustomerBuckets = newCustomerCounts.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    for (final entry in sortedNewCustomerBuckets) {
      final j = JalaliDate.fromDateTime(entry.key);
      newCustomerTrend.add(ReportTrendPoint(
        label: daily ? j.short : j.monthName,
        start: entry.key,
        revenue: 0,
        cost: 0,
        appointments: entry.value,
      ));
    }

    final completedGross = completed.fold<num>(0, (sum, appointment) {
      final snapshots = appointment.serviceSnapshots;
      if (snapshots.isEmpty) return sum + appointment.price;
      return sum + snapshots.fold<num>(0, (subtotal, snapshot) =>
          subtotal + ((snapshot['list_price'] as num?) ??
              (snapshot['price'] as num?) ?? 0));
    });
    final uniqueCustomers = filteredAppointments.map((item) => item.customerId).toSet().length;
    final receivables = completed.fold<num>(0, (sum, item) {
      final paid = allPayments.where((payment) => payment.appointmentId == item.id)
          .fold<int>(0, (subtotal, payment) => subtotal + payment.signedAmount);
      return sum + (item.price - paid).clamp(0, item.price);
    });
    final totalCost = expenseTotal;
    final margin = revenue == 0 ? 0 : (revenue - totalCost) * 100 / revenue;

    return ReportAnalytics(
      range: range,
      revenue: revenue,
      grossRevenue: completedGross,
      collectedRevenue: collectedRevenue,
      receivables: receivables,
      cost: totalCost,
      operatingExpense: totalCost,
      commissionCost: 0,
      payrollCost: 0,
      totalAppointments: filteredAppointments.length,
      completedAppointments: completed.length,
      cancelledAppointments: filteredAppointments.where((a) => a.status == AppointmentStatus.cancelled).length,
      noShowAppointments: filteredAppointments.where((a) => a.status == AppointmentStatus.noShow).length,
      uniqueCustomers: uniqueCustomers,
      statusCounts: statusCounts,
      operationalStatusCounts: statusCounts,
      trend: trend,
      employees: const [],
      services: serviceMetrics,
      recentAppointments: filteredAppointments.toList()
        ..sort((a, b) => b.startAt.compareTo(a.startAt)),
      recentTransactions: const [],
      costNote: 'هزینه‌ها بر اساس تاریخ هزینه و اسناد ثبت‌شده در Supabase محاسبه شده‌اند. حقوق و کمیسیون پرسنل در این گزارش تک‌مدیره لحاظ نشده است.',
      paymentsByMethod: paymentsByMethod,
      expensesByCategory: expensesByCategory,
      paymentTransactions: payments,
      businessExpenses: expenses,
      operationalAppointments: filteredAppointments,
      customerMetrics: customerMetrics,
      repeatCustomerRate: customerMetrics.isEmpty ? 0 :
          customerMetrics.where((item) => item.repeatVisits > 0).length * 100 / customerMetrics.length,
      newCustomers: newCustomers,
      oldCustomers: oldCustomers,
      loyalCustomers: customerMetrics.where((item) => item.isLoyal).length,
      inactiveCustomers: customerMetrics.where((item) => item.isInactive).length,
      atRiskCustomers: customerMetrics.where((item) => item.isAtRisk).length,
      previousPeriodRevenue: previousRevenue,
      previousPeriodCost: previousCost,
      previousPeriodAppointments: previousAppointments,
      profitMarginPercent: margin,
      newCustomerTrend: newCustomerTrend,
      averageAppointmentMinutes: completed.isEmpty ? 0 :
          completed.fold<int>(0, (sum, item) => sum + item.durationMinutes) / completed.length,
      revenueByCategory: revenueByCategory,
      filter: filter,
    );
  }
}
