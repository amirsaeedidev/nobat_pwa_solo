import '../../../../core/providers/db_bound_provider.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../data/mock/app_database.dart';
import '../../../../data/models/appointment.dart';
import '../../../../data/models/business_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../../data/models/employee.dart';
import '../../../../data/models/service.dart';
import '../../../../data/repositories/appointment_repository.dart';
import '../../../../data/repositories/service_repository.dart';

/// حالت نمایش تقویم.
enum CalendarView { daily, weekly, monthly }

/// مدیریت تقویم شمسی (روز/هفته/ماه)، فیلترها و خانه‌های زمانی.
/// ظرفیت و ساعات کاری متعلق به آرایشگاه است؛ نه پرسنل.
class CalendarProvider extends DbBoundProvider {
  CalendarProvider(
    this._appointments,
    this._services,
    this._settings,
    AppDatabase db,
  ) : super(db) {
    _today = JalaliDate.today();
    _anchor = _today;
    _selected = _today;
    load();
  }

  final AppointmentRepository _appointments;
  final ServiceRepository _services;
  final SettingsProvider _settings;

  late JalaliDate _today;
  late JalaliDate _anchor;
  late JalaliDate _selected;
  CalendarView _view = CalendarView.monthly;
  String? _serviceId;
  bool _loading = true;
  List<Appointment> _rangeAppointments = const [];
  List<Service> _serviceList = const [];
  int _loadGeneration = 0;
  Future<void>? _activeLoadFuture;

  JalaliDate get today => _today;
  JalaliDate get anchor => _anchor;
  JalaliDate get selected => _selected;
  CalendarView get view => _view;
  String? get serviceId => _serviceId;
  bool get loading => _loading;
  List<Service> get services => _serviceList;
  List<Appointment> get appointments => _rangeAppointments;

  void setView(CalendarView view) {
    _view = view;
    notifyListeners();
  }

  void setSelected(JalaliDate date) {
    _selected = date;
    _anchor = date;
    notifyListeners();
  }

  void selectToday() {
    _today = JalaliDate.today();
    _selected = _today;
    _anchor = _today;
    notifyListeners();
  }

  void setService(String? id) {
    _serviceId = id;
    load();
  }

  void next() {
    switch (_view) {
      case CalendarView.daily:
        _anchor = _anchor.addDays(1);
        _selected = _anchor;
      case CalendarView.weekly:
        _anchor = _anchor.addDays(7);
      case CalendarView.monthly:
        _anchor = _anchor.addMonths(1);
    }
    notifyListeners();
  }

  void previous() {
    switch (_view) {
      case CalendarView.daily:
        _anchor = _anchor.addDays(-1);
        _selected = _anchor;
      case CalendarView.weekly:
        _anchor = _anchor.addDays(-7);
      case CalendarView.monthly:
        _anchor = _anchor.addMonths(-1);
    }
    notifyListeners();
  }

  Future<void> load() {
    // Services and appointments are loaded as one shared snapshot; coalesce refresh taps.
    if (_activeLoadFuture != null) return _activeLoadFuture!;
    final generation = ++_loadGeneration;
    final future = _performLoad(generation);
    _activeLoadFuture = future;
    return future;
  }

  Future<void> _performLoad(int generation) async {
    _loading = true;
    notifyListeners();
    try {
      final services = await _services.fetchServices();
      final appointments = await _appointments.fetchAll();
      if (generation != _loadGeneration) return;
      _serviceList = services;
      _rangeAppointments = appointments;
    } catch (_) {
      if (generation != _loadGeneration) return;
      _serviceList = const [];
      _rangeAppointments = const [];
    } finally {
      if (generation == _loadGeneration) {
        _loading = false;
        _activeLoadFuture = null;
        notifyListeners();
      }
    }
  }

  @override
  void onDatabaseChanged() {
    // Invalidate the in-flight snapshot so appointment mutations trigger a fresh fetch.
    ++_loadGeneration;
    _activeLoadFuture = null;
    load();
  }

  /// همه نوبت‌های یک روز (با اعمال فیلتر خدمت).
  List<Appointment> appointmentsOn(JalaliDate date) {
    return _rangeAppointments.where((a) {
      if (!a.jalali.sameDay(date)) return false;
      if (_serviceId != null && !a.serviceIds.contains(_serviceId)) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.startAt.compareTo(b.startAt));
  }

  /// روزهای هفته جاری (شنبه تا جمعه) برای نمای هفتگی.
  List<JalaliDate> get weekDays {
    final start = _anchor.addDays(-_anchor.weekday);
    return [for (var i = 0; i < 7; i++) start.addDays(i)];
  }

  /// جدول ماه شمسی؛ چینش تاریخ‌ها با انتخابگر تاریخ مشترک است.
  List<CalendarCell> monthGrid(JalaliDate month) {
    return [
      for (final date in jalaliMonthGrid(month))
        CalendarCell(
          date: date,
          isCurrentMonth: date.year == month.year && date.month == month.month,
        ),
    ];
  }

  /// خانه‌های زمانی یک روز بر اساس ساعات کاری آرایشگاه و نوبت‌های ثبت‌شده.
  List<TimeSlot> slotsFor(JalaliDate date, {int? intervalMinutes}) {
    final stepMinutes = intervalMinutes ?? 30;
    final dayAppointments = appointmentsOn(date);
    final shifts = shiftsFor(date);
    final slots = <TimeSlot>[];
    for (final shift in shifts) {
      for (var minutes = shift.startMinutes; minutes < shift.endMinutes; minutes += stepMinutes) {
        final hour = minutes ~/ 60;
        final minute = minutes % 60;
        final start = date.toDateTime().add(Duration(hours: hour, minutes: minute));
        final busy = dayAppointments.where((a) {
          return !start.isBefore(a.startAt) && start.isBefore(a.endAt);
        }).toList();
        slots.add(TimeSlot(hour: hour, minute: minute, appointment: busy.isEmpty ? null : busy.first, isPast: date.sameDay(today) && DateTime.now().isAfter(start)));
      }
    }
    return slots;
  }

  /// ساعات کاری روز بر اساس تنظیمات مجموعه و استثنائات.
  List<Shift> shiftsFor(JalaliDate date) {
    final exception = exceptionFor(date);
    if (exception != null) {
      return exception.isClosed ? const <Shift>[] : exception.shifts;
    }
    return _settings.workingHours[date.weekday] ?? _settings.settings?.workSchedules[date.weekday] ?? const <Shift>[];
  }

  /// آیا روز تعطیل است؟
  ScheduleException? exceptionFor(JalaliDate date) {
    final key = date.toDateTime().toIso8601String().substring(0, 10);
    for (final exception in _settings.scheduleExceptions) {
      if (exception.dateKey == key) return exception;
    }
    return null;
  }

  bool isHoliday(JalaliDate date) {
    final exception = exceptionFor(date);
    if (exception != null) return exception.isClosed;
    return _settings.holidays.contains(date.weekday);
  }

  int get monthlyAppointmentsCount => _rangeAppointments
      .where((a) => a.jalali.month == _anchor.month && a.jalali.year == _anchor.year)
      .length;
}

/// یک خانه از جدول ماه.
class CalendarCell {
  const CalendarCell({required this.date, required this.isCurrentMonth});

  final JalaliDate date;
  final bool isCurrentMonth;
}

/// یک خانه زمانی در نمای روزانه.
class TimeSlot {
  const TimeSlot({
    required this.hour,
    required this.minute,
    this.appointment,
    this.isPast = false,
  });

  final int hour;
  final int minute;
  final Appointment? appointment;
  final bool isPast;

  bool get isBooked => appointment != null;
  String get label => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}
