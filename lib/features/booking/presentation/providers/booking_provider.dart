import '../../../../core/providers/db_bound_provider.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../data/mock/app_database.dart';
import '../../../../data/models/appointment.dart';
import '../../../../data/models/business_settings.dart';
import '../../../../data/models/customer.dart';
import '../../../../data/models/employee.dart';
import '../../../../data/models/enums.dart';
import '../../../../data/models/service.dart';
import '../../../../data/repositories/appointment_repository.dart';
import '../../../../data/repositories/customer_repository.dart';
import '../../../../data/repositories/service_repository.dart';
import '../../data/repositories/public_booking_repository.dart';

/// خانه زمانی قابل انتخاب در صفحه رزرو عمومی.
class BookingSlot {
  const BookingSlot({required this.start, required this.isAvailable, this.reason});

  final DateTime start;
  final bool isAvailable;
  final String? reason;

  String get label =>
      '${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}';
}

/// فرایند رزرو عمومی مشتری (بدون نیاز به نصب اپلیکیشن).
/// در نسخه تک‌نفره، ظرفیت بر اساس ساعات کاری آرایشگاه و نوبت‌های ثبت‌شده
/// محاسبه می‌شود و هیچ انتخاب پرسنلی وجود ندارد.
class BookingProvider extends DbBoundProvider {
  BookingProvider(
    this._appointments,
    this._services,
    this._customers,
    AppDatabase db, {
    PublicBookingRepository? publicBooking,
  })  : _publicBooking = publicBooking,
        super(db) {
    _date = JalaliDate.today();
    loadServices();
  }

  final AppointmentRepository _appointments;
  final ServiceRepository _services;
  final CustomerRepository _customers;
  final PublicBookingRepository? _publicBooking;

  bool get isPublicMode => _publicBooking != null;

  int _step = 0;
  Service? _service;
  late JalaliDate _date;
  BookingSlot? _slot;
  String _name = '';
  String _phone = '';
  String _note = '';
  bool _submitting = false;
  Appointment? _created;
  String? _error;

  List<Service> _availableServices = const [];
  List<BookingSlot> _slots = const [];
  bool _loading = true;
  int _catalogGeneration = 0;
  int _slotGeneration = 0;
  int _maxAdvanceDays = 30;

  int get step => _step;
  Service? get service => _service;
  JalaliDate get date => _date;
  BookingSlot? get slot => _slot;
  String get name => _name;
  String get phone => _phone;
  String get note => _note;
  bool get submitting => _submitting;
  Appointment? get created => _created;
  String? get error => _error;
  List<Service> get availableServices => _availableServices;
  List<BookingSlot> get slots => _slots;
  bool get loading => _loading;
  int get totalSteps => 3;

  bool get canProceed {
    switch (_step) {
      case 0:
        return _service != null;
      case 1:
        return _slot != null;
      case 2:
        return _name.trim().length >= 3 && _phone.trim().length >= 10;
      default:
        return false;
    }
  }

  @override
  void onDatabaseChanged() {
    if (isPublicMode) return;
    if (_services is MockServiceRepository) _refreshAfterDatabaseChange();
  }

  Future<void> _refreshAfterDatabaseChange() async {
    final generation = ++_catalogGeneration;
    try {
      final services = await _services.fetchServices(onlyActive: true);
      if (generation != _catalogGeneration) return;
      _availableServices = services;
      if (_service != null && !services.any((item) => item.id == _service!.id)) {
        _service = null;
        _slot = null;
        _slots = const [];
        _step = 0;
      } else if (_service != null) {
        await _loadSlots();
      }
    } catch (_) {
      if (_services is MockServiceRepository) {
        _availableServices = db.services.where((item) => item.isActive).toList();
      } else {
        _availableServices = const [];
      }
    }
    if (generation == _catalogGeneration) notifyListeners();
  }

  Future<void> loadServices() async {
    final generation = ++_catalogGeneration;
    _loading = true;
    notifyListeners();
    try {
      if (isPublicMode) {
        final catalog = await _publicBooking!.fetchCatalog();
        if (generation != _catalogGeneration) return;
        _availableServices = catalog.services;
        _maxAdvanceDays = catalog.maxAdvanceDays;
      } else {
        final services = await _services.fetchServices(onlyActive: true);
        if (generation != _catalogGeneration) return;
        _availableServices = services;
        _maxAdvanceDays = db.settings.bookingRules.maxAdvanceDays.clamp(7, 60);
      }
    } catch (error) {
      if (generation != _catalogGeneration) return;
      if (!isPublicMode && _services is MockServiceRepository) {
        _availableServices = db.services.where((service) => service.isActive).toList();
      } else {
        _availableServices = const [];
        _error = 'دریافت فهرست خدمات از سامانه ممکن نشد؛ اتصال را بررسی کنید.';
      }
    } finally {
      if (generation == _catalogGeneration) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  void nextStep() {
    if (_step < 2) {
      _step++;
      notifyListeners();
    }
  }

  void previousStep() {
    if (_step > 0) {
      _step--;
      notifyListeners();
    }
  }

  void goToStep(int step) {
    _step = step.clamp(0, 2);
    notifyListeners();
  }

  Future<void> selectService(Service service) async {
    _service = service;
    _slot = null;
    _step = 1;
    _error = null;
    notifyListeners();
    await _loadSlots();
  }

  void selectDate(JalaliDate date) {
    _date = date;
    _slot = null;
    _loadSlots();
    notifyListeners();
  }

  void selectSlot(BookingSlot slot) {
    if (!slot.isAvailable) return;
    _slot = slot;
    notifyListeners();
  }

  /// تاریخ‌های قابل انتخاب تا سقف مجاز رزرو.
  List<JalaliDate> get selectableDates {
    final today = JalaliDate.today();
    return [for (var i = 0; i < _maxAdvanceDays; i++) today.addDays(i)];
  }

  bool isDateEnabled(JalaliDate date) {
    if (date.toDateTime().isBefore(DateTime.now().subtract(const Duration(hours: 1)))) return false;
    if (isPublicMode) return true;
    final exception = _exceptionFor(date);
    if (exception != null) return !exception.isClosed;
    if (db.settings.holidays.contains(date.weekday)) return false;
    return date.weekday != 6;
  }

  ScheduleException? _exceptionFor(JalaliDate date) {
    final key = date.toDateTime().toIso8601String().substring(0, 10);
    for (final exception in db.settings.scheduleExceptions) {
      if (exception.dateKey == key) return exception;
    }
    return null;
  }

  List<Shift> _shiftsFor(JalaliDate date) {
    final exception = _exceptionFor(date);
    if (exception != null) {
      return exception.isClosed ? const <Shift>[] : exception.shifts;
    }
    return db.settings.workingHours[date.weekday] ??
        db.settings.workSchedules[date.weekday] ??
        const <Shift>[];
  }

  Future<void> _loadSlots() async {
    final generation = ++_slotGeneration;
    final service = _service;
    if (service == null) {
      _slots = const [];
      return;
    }
    _loading = true;
    notifyListeners();

    if (isPublicMode) {
      try {
        final availability = await _publicBooking!.fetchAvailability(
          serviceId: service.id,
          date: _date.toDateTime(),
        );
        if (generation != _slotGeneration) return;
        _slots = [
          for (final item in availability.slots)
            BookingSlot(start: item.startsAt, isAvailable: item.isAvailable, reason: item.reason),
        ];
        _error = null;
      } catch (_) {
        if (generation != _slotGeneration) return;
        _slots = const [];
        _error = 'دریافت زمان‌های آزاد ممکن نشد؛ اتصال را بررسی کنید.';
      } finally {
        if (generation == _slotGeneration) {
          _loading = false;
          notifyListeners();
        }
      }
      return;
    }

    List<Appointment> existing;
    try {
      existing = await _appointments.fetchForDay(_date.toDateTime());
    } catch (_) {
      if (generation != _slotGeneration) return;
      _slots = const [];
      _loading = false;
      _error = 'دریافت نوبت‌های ثبت‌شده ممکن نشد؛ اتصال و دسترسی حساب را بررسی کنید.';
      notifyListeners();
      return;
    }
    if (generation != _slotGeneration) return;
    final shifts = _shiftsFor(_date);
    final interval = db.settings.bookingRules.slotIntervalMinutes.clamp(15, 60);
    final slots = <BookingSlot>[];
    for (final shift in shifts) {
      for (var minutes = shift.startMinutes; minutes + service.durationMinutes <= shift.endMinutes; minutes += interval) {
        final start = _date.toDateTime().add(Duration(minutes: minutes));
        if (start.isBefore(DateTime.now())) {
          slots.add(BookingSlot(start: start, isAvailable: false, reason: 'گذشته'));
          continue;
        }
        final conflict = existing.any((a) {
          if (a.status == AppointmentStatus.cancelled || a.status == AppointmentStatus.rejected) return false;
          final end = start.add(Duration(minutes: service.durationMinutes + service.bufferMinutes));
          return a.startAt.isBefore(end) && start.isBefore(a.endAt);
        });
        final fitsShift = minutes + service.totalMinutes <= shift.endMinutes;
        slots.add(
          BookingSlot(
            start: start,
            isAvailable: !conflict && fitsShift,
            reason: conflict ? 'رزرو شده' : (fitsShift ? null : 'خارج از ساعات کاری'),
          ),
        );
      }
    }
    if (generation != _slotGeneration) return;
    _slots = slots;
    _loading = false;
    notifyListeners();
  }

  void setName(String value) {
    _name = value;
    notifyListeners();
  }

  void setPhone(String value) {
    _phone = value;
    notifyListeners();
  }

  void setNote(String value) {
    _note = value;
    notifyListeners();
  }

  /// ثبت نهایی رزرو (ساخت مشتری در صورت جدید بودن).
  Future<bool> submit() async {
    final service = _service;
    final slot = _slot;
    if (service == null || slot == null) {
      _error = 'لطفاً همه مراحل را تکمیل کنید';
      notifyListeners();
      return false;
    }
    _submitting = true;
    _error = null;
    notifyListeners();
    try {
      if (isPublicMode) {
        final appointment = await _publicBooking!.createBooking(
          service: service,
          startAt: slot.start,
          name: _name.trim(),
          phone: _phone.trim(),
          note: _note.trim(),
        );
        _created = appointment;
        _submitting = false;
        notifyListeners();
        return true;
      }

      final conflict = await _appointments.findConflict(
        employeeId: _ownerId,
        startAt: slot.start,
        durationMinutes: service.totalMinutes,
      );
      if (conflict != null) {
        _error = 'این زمان هم‌اکنون رزرو شده است. لطفاً زمان دیگری انتخاب کنید.';
        _submitting = false;
        notifyListeners();
        return false;
      }
      if (!db.isEmployeeAvailableAt(employeeId: _ownerId, startAt: slot.start, durationMinutes: service.totalMinutes)) {
        _error = 'این زمان خارج از ساعات کاری آرایشگاه است یا با فاصله بین نوبت‌ها تداخل دارد.';
        _submitting = false;
        notifyListeners();
        return false;
      }

      Customer? customer;
      customer = db.customers.where((item) => item.phone == _phone.trim()).firstOrNull;
      if (customer == null) {
        customer = Customer(
          id: 'cus-${DateTime.now().millisecondsSinceEpoch}',
          fullName: _name.trim(),
          phone: _phone.trim(),
          createdAt: DateTime.now(),
          tags: const ['رزرو آنلاین'],
        );
        await _customers.create(customer);
      }

      final reference = 'DT-${DateTime.now().microsecondsSinceEpoch}';
      final appointment = Appointment(
        id: 'apt-${DateTime.now().millisecondsSinceEpoch}',
        reference: reference,
        customerId: customer.id,
        customerName: customer.fullName,
        customerPhone: customer.phone,
        serviceIds: [service.id],
        serviceName: service.title,
        employeeId: _ownerId,
        employeeName: db.employees.firstOrNull?.fullName ?? '',
        startAt: slot.start,
        durationMinutes: service.totalMinutes,
        status: db.settings.bookingRules.requireConfirmation ? AppointmentStatus.pending : AppointmentStatus.confirmed,
        price: service.priceAt(slot.start),
        serviceSnapshots: [{
          'service_id': service.id,
          'title': service.title,
          'category': service.category,
          'price': service.priceAt(slot.start),
          'direct_cost': service.directCost,
          'duration_minutes': service.totalMinutes,
        }],
        note: _note,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        createdBy: 'صفحه رزرو آنلاین',
      );
      await _appointments.create(appointment);
      _created = appointment;
      _submitting = false;
      notifyListeners();
      return true;
    } catch (error) {
      _error = error is FormatException ? error.message : 'خطا در ثبت نوبت. لطفاً دوباره تلاش کنید.';
      _submitting = false;
      notifyListeners();
      return false;
    }
  }

  String get _ownerId => db.employees.firstOrNull?.id ?? '';

  /// بازنشانی فرایند برای رزرو جدید.
  void reset() {
    _step = 0;
    _service = null;
    _slot = null;
    _name = '';
    _phone = '';
    _note = '';
    _created = null;
    _error = null;
    _date = JalaliDate.today();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // مدیریت نوبت توسط مشتری (لغو / جابه‌جایی)
  // ---------------------------------------------------------------------------

  /// آیا مشتری می‌تواند این نوبت را لغو کند؟
  String? cancelBlockReason(Appointment appointment) {
    final rules = db.settings.bookingRules;
    if (!rules.allowCustomerCancel) return 'لغو نوبت توسط مشتری غیرفعال است.';
    final hours = appointment.startAt.difference(DateTime.now()).inHours;
    if (hours < rules.minHoursBeforeChange) {
      return 'تا شروع نوبت کمتر از ${rules.minHoursBeforeChange} ساعت باقی مانده است.';
    }
    return null;
  }

  /// آیا مشتری می‌تواند این نوبت را جابه‌جا کند؟
  String? rescheduleBlockReason(Appointment appointment) {
    final rules = db.settings.bookingRules;
    if (!rules.allowReschedule) return 'جابه‌جایی نوبت غیرفعال است.';
    if (appointment.rescheduleCount >= rules.maxReschedules) {
      return 'سقف جابه‌جایی (${rules.maxReschedules} بار) تکمیل شده است.';
    }
    final hours = appointment.startAt.difference(DateTime.now()).inHours;
    if (hours < rules.minHoursBeforeChange) {
      return 'تا شروع نوبت کمتر از ${rules.minHoursBeforeChange} ساعت باقی مانده است.';
    }
    return null;
  }

  Future<void> customerCancel(Appointment appointment, {String reason = 'لغو توسط مشتری'}) async {
    if (isPublicMode) {
      await _publicBooking!.cancel(
        reference: appointment.reference,
        phone: appointment.customerPhone,
        reason: reason,
      );
    } else {
      await _appointments.changeStatus(appointment, AppointmentStatus.cancelled, reason: reason);
    }
    notifyListeners();
  }

  Future<List<DateTime>> unavailableStartsForReschedule(Appointment appointment, JalaliDate date) async {
    if (isPublicMode) {
      final availability = await _publicBooking!.fetchAvailability(
        serviceId: appointment.serviceIds.first,
        date: date.toDateTime(),
      );
      return availability.slots.where((slot) => !slot.isAvailable).map((slot) => slot.startsAt).toList();
    }
    final existing = await _appointments.fetchForDay(date.toDateTime(), employeeId: appointment.employeeId);
    final starts = <DateTime>[];
    for (var hour = 8; hour < 21; hour++) {
      for (final minute in const [0, 15, 30, 45]) {
        final start = date.toDateTime().add(Duration(hours: hour, minutes: minute));
        final end = start.add(Duration(minutes: appointment.durationMinutes));
        final conflict = existing.any((item) {
          if (item.id == appointment.id ||
              item.status == AppointmentStatus.cancelled ||
              item.status == AppointmentStatus.rejected) return false;
          return item.startAt.isBefore(end) && start.isBefore(item.endAt);
        });
        if (conflict || start.isBefore(DateTime.now())) starts.add(start);
      }
    }
    return starts;
  }

  Future<bool> customerReschedule(Appointment appointment, DateTime newStart) async {
    try {
      if (isPublicMode) {
        await _publicBooking!.reschedule(
          reference: appointment.reference,
          phone: appointment.customerPhone,
          newStart: newStart,
        );
        notifyListeners();
        return true;
      }
      final conflict = await _appointments.findConflict(
        employeeId: appointment.employeeId,
        startAt: newStart,
        durationMinutes: appointment.durationMinutes,
        ignoreId: appointment.id,
      );
      if (conflict != null) {
        _error = 'این زمان قبلاً رزرو شده است.';
        notifyListeners();
        return false;
      }
      await _appointments.reschedule(appointment, newStart, byCustomer: true);
      notifyListeners();
      return true;
    } catch (error) {
      _error = error is FormatException ? error.message : 'جابه‌جایی نوبت ممکن نشد.';
      notifyListeners();
      return false;
    }
  }

  /// یافتن نوبت‌های مشتری با شماره موبایل.
  Future<List<Appointment>> lookup(String phone) async {
    final normalized = phone.trim();
    if (isPublicMode) {
      return _publicBooking!.lookup(phone: normalized);
    }
    final customer = db.customers.where((c) => c.phone == normalized).firstOrNull;
    if (customer == null) return const [];
    return _appointments.fetchForCustomer(customer.id);
  }

  Future<List<Appointment>> lookupByReference(String reference) async {
    final normalized = reference.trim();
    if (isPublicMode) {
      return _publicBooking!.lookupByReference(reference: normalized);
    }
    final appointment = db.appointments.where((a) => a.reference == normalized).firstOrNull;
    return appointment == null ? const [] : [appointment];
  }
}
