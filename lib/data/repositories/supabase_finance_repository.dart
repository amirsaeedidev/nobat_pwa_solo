import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/business_finance.dart';
import 'supabase_employee_repository.dart';

/// عملیات مالی کسب‌وکار روی Supabase.
///
/// تمام نوشتن‌ها از RPCهای اعتبارسنجی‌شده سرور عبور می‌کنند و خطاهای واقعی
/// (مانند «مبلغ از مانده بیشتر است» یا «کلید ضدتکرار تکراری») بدون تبدیل به
/// موفقیت جعلی به UI برمی‌گردند.
class SupabaseFinanceRepository {
  SupabaseFinanceRepository(this._client, this._scope);

  final SupabaseClient _client;
  final SupabaseEmployeeTenantScope _scope;

  static String _methodToDb(BusinessPaymentMethod method) =>
      method == BusinessPaymentMethod.bankTransfer ? 'bank_transfer' : method.name;

  static BusinessPaymentMethod _methodFromDb(String value) => switch (value) {
        'cash' => BusinessPaymentMethod.cash,
        'pos' => BusinessPaymentMethod.pos,
        'bank_transfer' => BusinessPaymentMethod.bankTransfer,
        'wallet' => BusinessPaymentMethod.wallet,
        _ => BusinessPaymentMethod.other,
      };

  static BusinessExpenseCategory _categoryFromDb(String value) =>
      BusinessExpenseCategory.values.firstWhere(
        (item) => item.name == value,
        orElse: () => BusinessExpenseCategory.other,
      );

  static BusinessExpenseStatus _statusFromDb(String value) => switch (value) {
        'pending' => BusinessExpenseStatus.pending,
        'reversed' => BusinessExpenseStatus.reversed,
        _ => BusinessExpenseStatus.posted,
      };

  Future<String> get _businessId => _scope.businessId;

  AppointmentPayment _mapPayment(Map<String, dynamic> row) => AppointmentPayment(
        id: row['id'].toString(),
        appointmentId: row['appointment_id'].toString(),
        customerId: row['customer_id']?.toString() ?? '',
        createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
        amount: (row['amount_toman'] as num?)?.toInt() ?? 0,
        method: _methodFromDb(row['method']?.toString() ?? 'other'),
        type: row['payment_type'] == 'refund' ? BusinessPaymentType.refund : BusinessPaymentType.receipt,
        description: row['description']?.toString() ?? '',
        reversesPaymentId: row['reverses_payment_id']?.toString(),
        idempotencyKey: row['idempotency_key']?.toString(),
      );

  BusinessExpense _mapExpense(Map<String, dynamic> row) => BusinessExpense(
        id: row['id'].toString(),
        createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
        amount: (row['amount_toman'] as num?)?.toInt() ?? 0,
        category: _categoryFromDb(row['category']?.toString() ?? 'other'),
        description: row['description']?.toString() ?? '',
        sourceDocumentId: row['source_document_id']?.toString() ?? '',
        createdBy: row['created_by']?.toString() ?? '',
        status: _statusFromDb(row['status']?.toString() ?? 'posted'),
      );

  Future<List<AppointmentPayment>> fetchPayments() async {
    final businessId = await _businessId;
    const pageSize = 500;
    var offset = 0;
    final result = <AppointmentPayment>[];
    while (true) {
      final rows = await _client
          .from('appointment_payments')
          .select('id, appointment_id, customer_id, amount_toman, method, payment_type, description, reverses_payment_id, idempotency_key, created_at')
          .eq('business_id', businessId)
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      result.addAll(rows.map((row) => _mapPayment(Map<String, dynamic>.from(row))));
      if (rows.length < pageSize) break;
      offset += pageSize;
    }
    return List.unmodifiable(result);
  }

  Future<List<BusinessExpense>> fetchExpenses() async {
    final businessId = await _businessId;
    const pageSize = 500;
    var offset = 0;
    final result = <BusinessExpense>[];
    while (true) {
      final rows = await _client
          .from('business_expenses')
          .select('id, amount_toman, category, description, source_document_id, status, created_by, created_at')
          .eq('business_id', businessId)
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      result.addAll(rows.map((row) => _mapExpense(Map<String, dynamic>.from(row))));
      if (rows.length < pageSize) break;
      offset += pageSize;
    }
    return List.unmodifiable(result);
  }

  Future<AppointmentPayment> recordPayment({
    required String appointmentId,
    required int amount,
    required BusinessPaymentMethod method,
    required String description,
    required String idempotencyKey,
  }) async {
    final businessId = await _businessId;
    final id = await _client.rpc('record_appointment_payment', params: {
      'p_business_id': businessId,
      'p_appointment_id': appointmentId,
      'p_amount_toman': amount,
      'p_method': _methodToDb(method),
      'p_payment_type': 'receipt',
      'p_description': description,
      'p_idempotency_key': idempotencyKey,
    });
    final row = await _client
        .from('appointment_payments')
        .select('id, appointment_id, customer_id, amount_toman, method, payment_type, description, reverses_payment_id, idempotency_key, created_at')
        .eq('id', id.toString())
        .single();
    return _mapPayment(Map<String, dynamic>.from(row));
  }

  Future<AppointmentPayment> refundPayment({
    required String paymentId,
    required int amount,
    required String description,
    required String idempotencyKey,
  }) async {
    final businessId = await _businessId;
    final original = await _client
        .from('appointment_payments')
        .select('id, appointment_id, method')
        .eq('business_id', businessId)
        .eq('id', paymentId)
        .single();
    final id = await _client.rpc('record_appointment_payment', params: {
      'p_business_id': businessId,
      'p_appointment_id': original['appointment_id'],
      'p_amount_toman': amount,
      'p_method': original['method'],
      'p_payment_type': 'refund',
      'p_description': description,
      'p_idempotency_key': idempotencyKey,
      'p_reverses_payment_id': paymentId,
    });
    final row = await _client
        .from('appointment_payments')
        .select('id, appointment_id, customer_id, amount_toman, method, payment_type, description, reverses_payment_id, idempotency_key, created_at')
        .eq('id', id.toString())
        .single();
    return _mapPayment(Map<String, dynamic>.from(row));
  }

  Future<BusinessExpense> addExpense({
    required int amount,
    required BusinessExpenseCategory category,
    required String description,
    required String sourceDocumentId,
    required String idempotencyKey,
    DateTime? expenseDate,
  }) async {
    final businessId = await _businessId;
    final date = expenseDate ?? DateTime.now();
    final id = await _client.rpc('record_business_expense', params: {
      'p_business_id': businessId,
      'p_amount_toman': amount,
      'p_category': category.name,
      'p_description': description,
      'p_expense_date': '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
      'p_payment_method': null,
      'p_source_document_id': sourceDocumentId,
      'p_related_appointment_id': null,
      'p_related_customer_id': null,
      'p_idempotency_key': idempotencyKey,
    });
    final row = await _client
        .from('business_expenses')
        .select('id, amount_toman, category, description, source_document_id, status, created_by, created_at')
        .eq('id', id.toString())
        .single();
    return _mapExpense(Map<String, dynamic>.from(row));
  }

  Future<void> reverseExpense({required String expenseId, required String reason}) async {
    final businessId = await _businessId;
    await _client.rpc('reverse_business_expense', params: {
      'p_business_id': businessId,
      'p_expense_id': expenseId,
      'p_reason': reason,
    });
  }
}
