import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../data/repositories/supabase_employee_repository.dart';
import '../../../core/services/supabase_service.dart';

class SavedReportView {
  const SavedReportView({
    required this.id, required this.name, required this.start,
    required this.endExclusive, required this.columns, required this.createdAt,
    this.serviceId, this.employeeId, this.customerId, this.statusName,
    this.category, this.paymentMethod, this.settlementStatusName,
    this.comparisonStart, this.comparisonEndExclusive, this.serviceSortName,
  });

  final String id, name, start, endExclusive;
  final List<String> columns;
  final DateTime createdAt;
  final String? serviceId, employeeId, customerId, statusName;
  final String? category, paymentMethod, settlementStatusName;
  final String? comparisonStart, comparisonEndExclusive, serviceSortName;

  Map<String, Object?> toJson() => {
    'id': id, 'name': name, 'start': start, 'endExclusive': endExclusive,
    'columns': columns, 'createdAt': createdAt.toIso8601String(),
    'serviceId': serviceId, 'employeeId': employeeId,
    'customerId': customerId, 'statusName': statusName,
    'category': category, 'paymentMethod': paymentMethod,
    'settlementStatusName': settlementStatusName,
    'comparisonStart': comparisonStart,
    'comparisonEndExclusive': comparisonEndExclusive,
    'serviceSortName': serviceSortName,
  };

  factory SavedReportView.fromJson(Map<String, dynamic> json) => SavedReportView(
    id: json['id'] as String, name: json['name'] as String,
    start: json['start'] as String, endExclusive: json['endExclusive'] as String,
    columns: (json['columns'] as List? ?? const []).cast<String>(),
    createdAt: DateTime.parse(json['createdAt'] as String),
    serviceId: json['serviceId'] as String?, employeeId: json['employeeId'] as String?,
    customerId: json['customerId'] as String?, statusName: json['statusName'] as String?,
    category: json['category'] as String?, paymentMethod: json['paymentMethod'] as String?,
    settlementStatusName: json['settlementStatusName'] as String?,
    comparisonStart: json['comparisonStart'] as String?,
    comparisonEndExclusive: json['comparisonEndExclusive'] as String?,
    serviceSortName: json['serviceSortName'] as String?,
  );
}

class ReportHistorySnapshot {
  const ReportHistorySnapshot({
    required this.id, required this.title, required this.range,
    required this.createdAt, required this.revenue, required this.cost,
    required this.appointments,
    required this.accountId,
    this.includesSalary = false,
    this.includesCommission = false,
  });

  final String id, title, range;
  final DateTime createdAt;
  final num revenue, cost;
  final int appointments;
  final String accountId;
  final bool includesSalary, includesCommission;
  num get profit => revenue - cost;

  Map<String, Object?> toJson() => {
    'id': id, 'title': title, 'range': range,
    'createdAt': createdAt.toIso8601String(),
    'revenue': revenue, 'cost': cost, 'appointments': appointments,
    'accountId': accountId, 'includesSalary': includesSalary,
    'includesCommission': includesCommission,
  };

  factory ReportHistorySnapshot.fromJson(Map<String, dynamic> json) => ReportHistorySnapshot(
    id: json['id'] as String, title: json['title'] as String,
    range: json['range'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    revenue: json['revenue'] as num, cost: json['cost'] as num,
    appointments: (json['appointments'] as num).toInt(),
    accountId: json['accountId'] as String? ?? '',
    includesSalary: json['includesSalary'] as bool? ?? false,
    includesCommission: json['includesCommission'] as bool? ?? false,
  );
}

/// ذخیره نماهای دلخواه و نسخه‌های تاریخچه گزارش در Supabase؛
/// هیچ داده‌ای به حافظه محلی دستگاه وابسته نیست.
class SavedReportStore {
  SavedReportStore() : _client = SupabaseService.client;

  final SupabaseClient? _client;
  SupabaseClient get _clientOrThrow =>
      _client ?? (throw StateError('اتصال Supabase برای ذخیره گزارش در دسترس نیست.'));
  late final SupabaseEmployeeTenantScope _scope =
      SupabaseEmployeeTenantScope(_clientOrThrow);

  Future<String> get _businessId => _scope.businessId;
  String get _userId {
    final id = _clientOrThrow.auth.currentUser?.id;
    if (id == null) throw StateError('برای ذخیره گزارش باید وارد حساب کاربری شوید.');
    return id;
  }

  Future<List<Map<String, dynamic>>> _load(String kind) async {
    final rows = await _clientOrThrow
        .from('saved_report_items')
        .select('id,payload,created_at')
        .eq('business_id', await _businessId)
        .eq('user_id', _userId)
        .eq('kind', kind)
        .order('created_at', ascending: false)
        .limit(kind == 'history' ? 20 : 100);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList(growable: false);
  }

  Future<List<SavedReportView>> loadViews() async =>
      (await _load('view')).map((row) =>
          SavedReportView.fromJson(Map<String, dynamic>.from(row['payload'] as Map)))
          .toList(growable: false);

  Future<void> saveView(SavedReportView view) async {
    await _clientOrThrow.from('saved_report_items').upsert({
      'id': view.id,
      'business_id': await _businessId,
      'user_id': _userId,
      'kind': 'view',
      'payload': view.toJson(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'id');
  }

  Future<void> deleteView(String id) async {
    await _clientOrThrow.from('saved_report_items')
        .delete()
        .eq('business_id', await _businessId)
        .eq('user_id', _userId)
        .eq('kind', 'view')
        .eq('id', id);
  }

  Future<List<ReportHistorySnapshot>> loadHistory({
    String accountId = '',
    bool canViewSalary = true,
    bool canViewCommission = true,
  }) async {
    final rows = await _load('history');
    return rows.map((row) =>
        ReportHistorySnapshot.fromJson(Map<String, dynamic>.from(row['payload'] as Map)))
        // Supabase RLS already scopes rows to the authenticated user and
        // active business. Do not filter by a device-local account id: it may
        // differ after reinstalling the app on another phone.
        .where((item) =>
          (!item.includesSalary || canViewSalary) &&
          (!item.includesCommission || canViewCommission))
        .toList(growable: false);
  }

  Future<void> addHistory(ReportHistorySnapshot snapshot) async {
    await _clientOrThrow.from('saved_report_items').insert({
      'id': snapshot.id,
      'business_id': await _businessId,
      'user_id': _userId,
      'kind': 'history',
      'payload': snapshot.toJson(),
    });
  }
}
