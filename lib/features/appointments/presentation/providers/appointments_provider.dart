import 'dart:async';

import '../../../../core/models/page_result.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/providers/db_bound_provider.dart';
import '../../../../core/models/app_failure.dart';
import '../../../../data/models/appointment.dart';
import '../../../../data/models/appointment_receipt.dart';
import '../../../../data/models/enums.dart';
import '../../../../data/repositories/appointment_repository.dart';
import '../../../sms/presentation/providers/sms_provider.dart';

/// جست‌وجو، فیلتر، صفحه‌بندی و عملیات نوبت‌ها.
class AppointmentsProvider extends DbBoundProvider {
  AppointmentsProvider(this._repository, super.db, {SmsProvider? smsProvider})
      : _smsProvider = smsProvider {
    unawaited(load());
    unawaited(refreshReceipts());
  }

  final AppointmentRepository _repository;
  final SmsProvider? _smsProvider;

  String _smsDate(DateTime value) => JalaliDate.fromDateTime(value).numeric;

  String _smsTime(DateTime value) =>
      FaNum.convert('${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}');

  Map<String, String> _smsValues(
    Appointment appointment, {
    DateTime? oldStart,
    DateTime? newStart,
  }) {
    final current = newStart ?? appointment.startAt;
    return {
      '{نام مشتری}': appointment.customerName,
      '{نام خدمت}': appointment.serviceName,
      '{تاریخ نوبت}': _smsDate(current),
      '{ساعت نوبت}': _smsTime(current),
      '{کد پیگیری}': appointment.reference,
      '{نام مجموعه}': db.settings.name,
      '{تاریخ قبلی}': oldStart == null ? '' : _smsDate(oldStart),
      '{ساعت قبلی}': oldStart == null ? '' : _smsTime(oldStart),
      '{تاریخ جدید}': newStart == null ? '' : _smsDate(newStart),
      '{ساعت جدید}': newStart == null ? '' : _smsTime(newStart),
    };
  }

  Future<void> _sendAppointmentSms(
    String templateKey,
    Appointment appointment, {
    DateTime? oldStart,
    DateTime? newStart,
  }) async {
    final sms = _smsProvider;
    if (sms == null || appointment.customerPhone.trim().isEmpty) return;
    try {
      await sms.sendTemplate(
        templateKey: templateKey,
        recipient: appointment.customerName,
        phone: appointment.customerPhone,
        appointmentId: appointment.id,
        values: _smsValues(appointment, oldStart: oldStart, newStart: newStart),
      );
    } catch (_) {
      // پیامک نباید باعث Rollback یا شکست عملیات اصلی نوبت شود.
    }
  }

  PageResult<Appointment> _page = PageResult.empty(pageSize: 8);
  AppointmentFilter _filter = const AppointmentFilter();
  bool _loading = true;
  String? _loadNotice;
  bool _busy = false;
  int _pageNumber = 1;
  int _pageSize = 8;
  bool _ascending = false;
  int _loadGeneration = 0;
  int _receiptLoadGeneration = 0;
  bool _receiptsLoading = true;
  String? _receiptLoadNotice;
  List<AppointmentReceipt> _pendingReceipts = const [];
  List<AppointmentReceipt> _receipts = const [];
  final Map<String, Appointment> _detailCache = {};
  final Map<String, Future<Appointment?>> _detailRequests = {};

  PageResult<Appointment> get page => _page;
  List<Appointment> get items => _page.items;
  AppointmentFilter get filter => _filter;
  bool get loading => _loading;
  String? get loadNotice => _loadNotice;
  bool get busy => _busy;
  int get pageNumber => _pageNumber;
  int get pageSize => _pageSize;
  bool get receiptsLoading => _receiptsLoading;
  String? get receiptLoadNotice => _receiptLoadNotice;
  List<AppointmentReceipt> get pendingReceipts => _pendingReceipts;
  List<AppointmentReceipt> get receipts => _receipts;

  Future<void> load() async {
    final generation = ++_loadGeneration;
    _loading = true;
    notifyListeners();
    try {
      _loadNotice = null;
      final page = await _repository.fetchAppointments(
        filter: _filter,
        page: _pageNumber,
        pageSize: _pageSize,
        ascending: _ascending,
      );
      if (generation != _loadGeneration) return;
      _page = page;
    } catch (error) {
      if (generation != _loadGeneration) return;
      _loadNotice = AppFailure.from(error, fallback: AppErrorKind.fetch).persianMessage;
      _page = PageResult.empty(pageSize: _pageSize);
    } finally {
      if (generation == _loadGeneration) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<List<AppointmentReceipt>> receiptsByStatus(String status) {
    return _repository.fetchReceiptsByStatus(status);
  }

  Future<void> reviewReceipt(String receiptId, {required bool approved}) async {
    _busy = true;
    notifyListeners();
    try {
      AppointmentReceipt? receipt;
      for (final item in _receipts) {
        if (item.id == receiptId) {
          receipt = item;
          break;
        }
      }
      await _repository.reviewReceipt(receiptId, approved: approved);
      if (receipt != null) {
        await _sendAppointmentSms(
          approved ? 'receipt_approved' : 'receipt_rejected',
          receipt.appointment,
        );
      }
      await Future.wait([load(), refreshReceipts()]);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshReceipts() async {
    final generation = ++_receiptLoadGeneration;
    _receiptsLoading = true;
    notifyListeners();
    try {
      final groups = await Future.wait([
        _repository.fetchReceiptsByStatus('pending'),
        _repository.fetchReceiptsByStatus('approved'),
        _repository.fetchReceiptsByStatus('rejected'),
      ]);
      if (generation != _receiptLoadGeneration) return;
      _pendingReceipts = groups[0];
      _receipts = [...groups[0], ...groups[1], ...groups[2]];
      _receiptLoadNotice = null;
    } catch (error) {
      if (generation != _receiptLoadGeneration) return;
      _receiptLoadNotice = AppFailure.from(error, fallback: AppErrorKind.fetch).persianMessage;
    } finally {
      if (generation == _receiptLoadGeneration) {
        _receiptsLoading = false;
        notifyListeners();
      }
    }
  }

  @override
  void onDatabaseChanged() {
    // Supabase remains the source of truth; local sync notifications only trigger refetches.
    unawaited(load());
    unawaited(refreshReceipts());
  }


  void setQuery(String query) {
    _filter = _filter.copyWith(query: query);
    _pageNumber = 1;
    load();
  }

  void setStatus(AppointmentStatus? status) {
    _filter = status == null ? _filter.copyWith(clearStatus: true) : _filter.copyWith(status: status);
    _pageNumber = 1;
    load();
  }

  void setService(String? serviceId) {
    _filter = serviceId == null ? _filter.copyWith(clearService: true) : _filter.copyWith(serviceId: serviceId);
    _pageNumber = 1;
    load();
  }

  void setEmployee(String? employeeId) {
    _filter = employeeId == null ? _filter.copyWith(clearEmployee: true) : _filter.copyWith(employeeId: employeeId);
    _pageNumber = 1;
    load();
  }

  void setDateRange(JalaliDate? from, JalaliDate? to) {
    _filter = _filter.copyWith(
      fromDate: from,
      toDate: to,
      clearDates: from == null && to == null,
    );
    _pageNumber = 1;
    load();
  }

  void clearFilters() {
    _filter = AppointmentFilter(query: _filter.query);
    _pageNumber = 1;
    load();
  }

  void goToPage(int page) {
    _pageNumber = page.clamp(1, _page.totalPages == 0 ? 1 : _page.totalPages);
    load();
  }

  void setPageSize(int size) {
    _pageSize = size;
    _pageNumber = 1;
    load();
  }

  void toggleSort() {
    _ascending = !_ascending;
    load();
  }

  // ---------------------------------------------------------------------------
  // عملیات
  // ---------------------------------------------------------------------------

  /// بررسی تداخل زمانی پیش از ثبت.
  Future<Appointment?> checkConflict({
    required String employeeId,
    required DateTime startAt,
    required int durationMinutes,
    String? ignoreId,
  }) {
    return _repository.findConflict(
      employeeId: employeeId,
      startAt: startAt,
      durationMinutes: durationMinutes,
      ignoreId: ignoreId,
    );
  }

  Future<bool> create(Appointment appointment) async {
    _busy = true;
    notifyListeners();
    try {
      await _repository.create(appointment);
      await _sendAppointmentSms(
        appointment.status == AppointmentStatus.confirmed ? 'confirmation' : 'booking_received',
        appointment,
      );
      await load();
      return true;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> update(Appointment appointment) async {
    _busy = true;
    notifyListeners();
    try {
      final previous = await _repository.findById(appointment.id);
      await _repository.update(appointment);
      if (previous != null && previous.startAt != appointment.startAt) {
        await _sendAppointmentSms(
          'reschedule',
          appointment,
          oldStart: previous.startAt,
          newStart: appointment.startAt,
        );
      }
      await load();
      await _refreshCachedAppointment(appointment.id);
      return true;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> changeStatus(Appointment appointment, AppointmentStatus status, {String? reason}) async {
    await _repository.changeStatus(appointment, status, reason: reason);
    final templateKey = switch (status) {
      AppointmentStatus.confirmed => 'confirmation',
      AppointmentStatus.cancelled => 'cancellation',
      AppointmentStatus.rejected => 'rejection',
      AppointmentStatus.noShow => 'no_show',
      _ => null,
    };
    if (templateKey != null && appointment.status != status) {
      await _sendAppointmentSms(templateKey, appointment);
    }
    await load();
    await _refreshCachedAppointment(appointment.id);
  }

  Future<void> reschedule(Appointment appointment, DateTime newStart) async {
    await _repository.reschedule(appointment, newStart);
    await _sendAppointmentSms(
      'reschedule',
      appointment,
      oldStart: appointment.startAt,
      newStart: newStart,
    );
    await load();
    await _refreshCachedAppointment(appointment.id);
  }

  Future<void> delete(String id) async {
    await _repository.delete(id);
    _detailCache.remove(id);
    _detailRequests.remove(id);
    await load();
  }

  Future<List<Appointment>> forCustomer(String customerId) => _repository.fetchForCustomer(customerId);

  Future<List<Appointment>> forDay(DateTime day, {String? employeeId, String? serviceId}) =>
      _repository.fetchForDay(day, employeeId: employeeId, serviceId: serviceId);

  Future<Appointment?> byId(String id) {
    final cached = _detailCache[id];
    if (cached != null) return Future.value(cached);
    return _detailRequests.putIfAbsent(id, () async {
      try {
        final appointment = await _repository.findById(id);
        if (appointment != null) _detailCache[id] = appointment;
        return appointment;
      } finally {
        _detailRequests.remove(id);
      }
    });
  }

  Future<void> _refreshCachedAppointment(String id) async {
    if (!_detailCache.containsKey(id)) return;
    final refreshed = await _repository.findById(id);
    if (refreshed == null) {
      _detailCache.remove(id);
    } else {
      _detailCache[id] = refreshed;
    }
    notifyListeners();
  }

  /// دسترسی همگام فقط به اطلاعاتی که قبلاً بارگذاری شده‌اند.
  Appointment? appointmentById(String id) {
    final cached = _detailCache[id];
    if (cached != null) return cached;
    for (final item in _page.items) {
      if (item.id == id) return item;
    }
    return null;
  }

  List<Appointment> get allAppointments => const [];
}
