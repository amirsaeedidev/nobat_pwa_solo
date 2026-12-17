import '../../core/utils/fa_num.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/page_result.dart';
import '../models/appointment.dart';
import '../models/appointment_receipt.dart';
import '../models/enums.dart';
import 'appointment_repository.dart';
import 'supabase_employee_repository.dart';

/// Appointment repository backed by the normalized Supabase appointment
/// tables and their validated lifecycle RPCs.
class SupabaseAppointmentRepository implements AppointmentRepository {
  SupabaseAppointmentRepository(this.client, this.scope);

  final SupabaseClient client;
  final SupabaseEmployeeTenantScope scope;

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );

  static String _uuid(String value, String field) {
    if (!_uuidPattern.hasMatch(value)) {
      throw ArgumentError.value(value, field, 'شناسه باید UUID معتبر باشد.');
    }
    return value;
  }

  Future<String> get _businessId => scope.businessId;

  static String _statusKey(AppointmentStatus status) => switch (status) {
        AppointmentStatus.pending => 'pending',
        AppointmentStatus.confirmed => 'confirmed',
        AppointmentStatus.completed => 'completed',
        AppointmentStatus.cancelled => 'cancelled',
        AppointmentStatus.rejected => 'rejected',
        AppointmentStatus.noShow => 'no_show',
      };

  static Appointment _mapAppointment(Map<String, dynamic> row) {
    final rawServices = row['appointment_services'] as List? ?? const [];
    final services = rawServices
        .map((raw) => Map<String, dynamic>.from(raw as Map))
        .toList(growable: false);
    final customer = row['customers'] is Map
        ? Map<String, dynamic>.from(row['customers'] as Map)
        : <String, dynamic>{};
    final employee = row['employees'] is Map
        ? Map<String, dynamic>.from(row['employees'] as Map)
        : <String, dynamic>{};
    final startAt = DateTime.parse(row['starts_at'].toString()).toLocal();
    final endAt = DateTime.parse(row['ends_at'].toString()).toLocal();
    final duration = services.fold<int>(
      0,
      (sum, service) => sum + ((service['duration_minutes'] as num?)?.toInt() ?? 0),
    );
    final rawStatus = row['status']?.toString() ?? 'pending';
    final status = rawStatus == 'no_show'
        ? AppointmentStatus.noShow
        : AppointmentStatus.fromKey(rawStatus);
    final serviceNames = services
        .map((service) => service['title_snapshot']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList(growable: false);
    final normalizedSnapshots = services.map((service) => <String, dynamic>{
          ...service,
          'title': service['title_snapshot'],
          'category': service['category_snapshot'],
          'description': service['description_snapshot'],
          'price': service['price_toman'],
          'list_price': service['list_price_toman_snapshot'],
          'discount': service['discount_toman_snapshot'],
          'direct_cost': service['direct_cost_toman_snapshot'],
          'commission_rate_bps': service['commission_rate_bps_snapshot'],
          'fixed_commission_amount': service['fixed_commission_amount_toman_snapshot'],
        }).toList(growable: false);

    final bookingSource = row['booking_source']?.toString() ?? 'admin';

    return Appointment(
      id: row['id'].toString(),
      reference: row['reference']?.toString() ?? '',
      customerId: row['customer_id'].toString(),
      customerName: customer['full_name']?.toString() ?? '',
      customerPhone: customer['phone']?.toString() ?? '',
      serviceIds: services.map((service) => service['service_id'].toString()).toList(growable: false),
      serviceName: serviceNames.join('، '),
      employeeId: row['employee_id'].toString(),
      employeeName: employee['full_name']?.toString() ?? '',
      startAt: startAt,
      durationMinutes: duration > 0 ? duration : endAt.difference(startAt).inMinutes,
      status: status,
      note: row['note']?.toString() ?? '',
      price: row['price_toman'] as num? ?? 0,
      createdAt: row['created_at'] == null ? null : DateTime.tryParse(row['created_at'].toString())?.toLocal(),
      updatedAt: row['updated_at'] == null ? null : DateTime.tryParse(row['updated_at'].toString()),
      rescheduleCount: (row['reschedule_count'] as num? ?? 0).toInt(),
      cancelReason: row['cancel_reason']?.toString(),
      totalChanges: (row['reschedule_count'] as num? ?? 0).toInt(),
      createdBy: bookingSource == 'public_form' ? 'فرم رزرو آنلاین' : 'ادمین',
      serviceSnapshots: normalizedSnapshots,
      bookingSource: bookingSource,
      receiptStatus: row['receipt_status']?.toString(),
    );
  }

  Future<PageResult<Appointment>> _list({
    String query = '',
    AppointmentStatus? status,
    String? serviceId,
    String? employeeId,
    String? customerId,
    DateTime? from,
    DateTime? to,
    int page = 1,
    int pageSize = 20,
    bool ascending = false,
  }) async {
    final businessId = await _businessId;
    final response = await client.rpc(
      'list_appointments',
      params: {
        'p_business_id': businessId,
        'p_query': query,
        'p_status': status == null ? null : _statusKey(status),
        'p_service_id': serviceId == null ? null : _uuid(serviceId, 'serviceId'),
        'p_employee_id': employeeId == null ? null : _uuid(employeeId, 'employeeId'),
        'p_customer_id': customerId == null ? null : _uuid(customerId, 'customerId'),
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
        'p_page': page,
        'p_page_size': pageSize.clamp(1, 100),
        'p_ascending': ascending,
      },
    );
    final payload = Map<String, dynamic>.from(response as Map);
    final items = (payload['items'] as List? ?? const [])
        .map((raw) => _mapAppointment(Map<String, dynamic>.from(raw as Map)))
        .toList(growable: false);
    return PageResult(
      items: items,
      total: (payload['total'] as num? ?? items.length).toInt(),
      page: (payload['page'] as num? ?? page).toInt(),
      pageSize: (payload['page_size'] as num? ?? pageSize).toInt(),
    );
  }

  @override
  Future<PageResult<Appointment>> fetchAppointments({
    AppointmentFilter filter = const AppointmentFilter(),
    int page = 1,
    int pageSize = 8,
    bool ascending = true,
  }) {
    final from = filter.fromDate?.toDateTime();
    final to = filter.toDate?.addDays(1).toDateTime();
    return _list(
      query: FaNum.toLatin(filter.query),
      status: filter.status,
      serviceId: filter.serviceId,
      employeeId: filter.employeeId,
      from: from,
      to: to,
      page: page,
      pageSize: pageSize,
      ascending: ascending,
    );
  }

  @override
  Future<List<Appointment>> fetchAll({
    AppointmentFilter filter = const AppointmentFilter(),
  }) async {
    final result = <Appointment>[];
    var page = 1;
    PageResult<Appointment> current;
    do {
      current = await fetchAppointments(
        filter: filter,
        page: page,
        pageSize: 100,
        ascending: true,
      );
      result.addAll(current.items);
      page++;
    } while (current.hasNext);
    return result;
  }

  @override
  Future<List<Appointment>> fetchForDay(
    DateTime day, {
    String? employeeId,
    String? serviceId,
  }) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    final appointments = <Appointment>[];
    var page = 1;
    PageResult<Appointment> current;
    do {
      current = await _list(
        employeeId: employeeId,
        serviceId: serviceId,
        from: start,
        to: end,
        page: page,
        pageSize: 100,
        ascending: true,
      );
      appointments.addAll(current.items);
      page++;
    } while (current.hasNext);
    return appointments;
  }

  @override
  Future<List<Appointment>> fetchForCustomer(String customerId) async {
    final result = <Appointment>[];
    var page = 1;
    PageResult<Appointment> current;
    do {
      current = await _list(
        customerId: customerId,
        page: page,
        pageSize: 100,
        ascending: false,
      );
      result.addAll(current.items);
      page++;
    } while (current.hasNext);
    return result;
  }

  @override
  Future<Appointment?> findById(String id) async {
    final result = await _list(query: id, page: 1, pageSize: 1, ascending: false);
    return result.items.isEmpty ? null : result.items.first;
  }

  @override
  Future<Appointment?> findConflict({
    required String employeeId,
    required DateTime startAt,
    required int durationMinutes,
    String? ignoreId,
  }) async {
    final businessId = await _businessId;
    final endAt = startAt.add(Duration(minutes: durationMinutes));
    var query = client
        .from('appointments')
        .select('id')
        .eq('business_id', businessId)
        .eq('employee_id', _uuid(employeeId, 'employeeId'))
        .isFilter('deleted_at', null)
        .inFilter('status', ['pending', 'confirmed'])
        .lt('starts_at', endAt.toUtc().toIso8601String())
        .gt('ends_at', startAt.toUtc().toIso8601String());
    if (ignoreId != null) query = query.neq('id', _uuid(ignoreId, 'ignoreId'));
    final row = await query.limit(1).maybeSingle();
    if (row == null) return null;
    return findById(row['id'].toString());
  }

  @override
  Future<void> create(Appointment appointment) async {
    final businessId = await _businessId;
    await client.rpc(
      'create_appointment',
      params: {
        'p_business_id': businessId,
        'p_customer_id': _uuid(appointment.customerId, 'customerId'),
        'p_employee_id': _uuid(appointment.employeeId, 'employeeId'),
        'p_starts_at': appointment.startAt.toUtc().toIso8601String(),
        'p_service_ids': appointment.serviceIds.map((id) => _uuid(id, 'serviceId')).toList(),
        'p_reference': '', // Server-side create_appointment generates the unique six-digit reference.
        'p_note': appointment.note,
        'p_idempotency_key': appointment.id,
      },
    );
  }

  @override
  Future<void> update(Appointment appointment) async {
    await client.rpc(
      'update_appointment',
      params: {
        'p_appointment_id': _uuid(appointment.id, 'appointmentId'),
        'p_customer_id': _uuid(appointment.customerId, 'customerId'),
        'p_employee_id': _uuid(appointment.employeeId, 'employeeId'),
        'p_starts_at': appointment.startAt.toUtc().toIso8601String(),
        'p_service_ids': appointment.serviceIds.map((id) => _uuid(id, 'serviceId')).toList(),
        'p_note': appointment.note,
      },
    );
  }

  @override
  Future<void> changeStatus(
    Appointment appointment,
    AppointmentStatus status, {
    String? reason,
  }) async {
    await client.rpc(
      'set_appointment_status',
      params: {
        'p_appointment_id': _uuid(appointment.id, 'appointmentId'),
        'p_status': _statusKey(status),
        'p_reason': reason,
      },
    );
  }

  @override
  Future<void> reschedule(
    Appointment appointment,
    DateTime newStart, {
    bool byCustomer = false,
  }) async {
    await client.rpc(
      'reschedule_appointment',
      params: {
        'p_appointment_id': _uuid(appointment.id, 'appointmentId'),
        'p_new_starts_at': newStart.toUtc().toIso8601String(),
      },
    );
  }

  @override
  Future<void> delete(String id) async {
    await client.rpc(
      'delete_appointment',
      params: {
        'p_appointment_id': _uuid(id, 'appointmentId'),
        'p_reason': 'حذف امن از پنل مدیریت',
      },
    );
  }

  @override
  Future<List<AppointmentReceipt>> fetchPendingReceipts() => fetchReceiptsByStatus('pending');

  @override
  Future<List<AppointmentReceipt>> fetchReceiptsByStatus(String status) async {
    if (!const {'pending', 'approved', 'rejected'}.contains(status)) {
      throw ArgumentError.value(status, 'status', 'وضعیت رسید معتبر نیست.');
    }
    final businessId = await _businessId;
    final rows = await client
        .from('appointment_receipts')
        .select(
          'id,storage_path,mime_type,file_size_bytes,submitted_at,status,rejection_reason,'
          'appointments!inner(id,reference,customer_id,employee_id,starts_at,ends_at,status,note,'
          'price_toman,created_by,created_at,updated_at,booking_source,cancel_reason,reschedule_count,'
          'customers(full_name,phone),employees(full_name),'
          'appointment_services(service_id,title_snapshot,category_snapshot,description_snapshot,'
          'duration_minutes,price_toman,list_price_toman_snapshot,discount_toman_snapshot,'
          'commission_rate_bps_snapshot,fixed_commission_amount_toman_snapshot,sort_order))',
        )
        .eq('business_id', businessId)
        .eq('status', status)
        .order('submitted_at', ascending: false)
        .limit(50);

    return Future.wait(rows.map((raw) async {
      final row = Map<String, dynamic>.from(raw);
      final appointmentRow = Map<String, dynamic>.from(row['appointments'] as Map);
      appointmentRow['receipt_status'] = row['status']?.toString();
      final storagePath = row['storage_path'].toString();
      final signedUrl = await client.storage
          .from('appointment-receipts')
          .createSignedUrl(storagePath, 3600);
      return AppointmentReceipt(
        id: row['id'].toString(),
        appointment: _mapAppointment(appointmentRow),
        storagePath: storagePath,
        imageUrl: signedUrl,
        mimeType: row['mime_type'].toString(),
        fileSizeBytes: (row['file_size_bytes'] as num? ?? 0).toInt(),
        submittedAt: DateTime.parse(row['submitted_at'].toString()).toLocal(),
        status: row['status']?.toString() ?? status,
        rejectionReason: row['rejection_reason']?.toString(),
      );
    }));
  }

  @override
  Future<void> reviewReceipt(String receiptId, {required bool approved, String? rejectionReason}) async {
    await client.rpc(
      'review_appointment_receipt',
      params: {
        'p_receipt_id': _uuid(receiptId, 'receiptId'),
        'p_decision': approved ? 'approved' : 'rejected',
        'p_rejection_reason': approved ? null : rejectionReason?.trim(),
      },
    );
  }
}
