import 'dart:async';

import '../../../../core/providers/db_bound_provider.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../core/models/app_failure.dart';
import '../../../../data/mock/app_database.dart';
import '../../../../data/models/appointment.dart';
import '../../../../data/models/dashboard_stats.dart';
import '../../../../data/models/report_analytics.dart';
import '../../../../data/repositories/dashboard_repository.dart';
import '../../../../data/repositories/appointment_repository.dart';

/// وضعیت صفحه پیشخوان.
class DashboardProvider extends DbBoundProvider {
  DashboardProvider(this._repository, AppDatabase db, {AppointmentRepository? appointmentRepository, this.isAdminView = true}) : _appointmentRepository = appointmentRepository, super(db) {
    load();
  }

  final DashboardRepository _repository;
  final AppointmentRepository? _appointmentRepository;
  DateTime _selectedDay = DateTime.now();
  List<Appointment> _dayAppointments = const [];
  final bool isAdminView;

  DashboardStats? _stats;
  List<Appointment> _upcoming = const [];
  List<RevenuePoint> _revenueSeries = const [];
  bool _loading = true;
  bool _error = false;
  AppFailure? _failure;
  StatsPeriod _period = StatsPeriod.weekly;
  ReportAnalytics? _analytics;
  ReportAnalyticsFilter _analyticsFilter = const ReportAnalyticsFilter();
  bool _analyticsError = false;
  int _loadGeneration = 0;
  int _statsGeneration = 0;
  int _dayLoadGeneration = 0;
  int _analyticsGeneration = 0;
  StatsPeriod? _activeLoadPeriod;
  Future<void>? _activeLoadFuture;

  DashboardStats? get stats => _stats;
  List<Appointment> get upcoming => _upcoming;
  List<RevenuePoint> get revenueSeries => _revenueSeries;
  bool get loading => _loading;
  bool get error => _error;
  AppFailure? get failure => _failure;
  StatsPeriod get period => _period;
  ReportAnalytics? get analytics => _analytics;
  ReportAnalyticsFilter get analyticsFilter => _analyticsFilter;
  bool get analyticsError => _analyticsError;
  DateTime get selectedDay => _selectedDay;
  List<Appointment> get dayAppointments => _dayAppointments;

  Future<void> load() {
    // Coalesce identical dashboard refreshes; newer periods still supersede old responses.
    if (_activeLoadPeriod == _period && _activeLoadFuture != null) {
      return _activeLoadFuture!;
    }
    final period = _period;
    final generation = ++_loadGeneration;
    final statsGeneration = ++_statsGeneration;
    _activeLoadPeriod = period;
    final future = _performLoad(generation, statsGeneration, period);
    _activeLoadFuture = future;
    return future;
  }

  Future<void> _performLoad(
    int generation,
    int statsGeneration,
    StatsPeriod period,
  ) async {
    _loading = true;
    _error = false;
    _failure = null;
    notifyListeners();
    try {
      // Load independent dashboard sections concurrently instead of serial network waits.
      final results = await Future.wait<Object>([
        _repository.fetchStats(period: period),
        _repository.fetchUpcoming(limit: 4),
        _appointmentRepository?.fetchForDay(_selectedDay) ??
            Future<List<Appointment>>.value(const []),
        _repository.fetchRevenueSeries(months: 6),
      ]);
      if (generation != _loadGeneration) return;
      if (statsGeneration == _statsGeneration && period == _period) {
        _stats = results[0] as DashboardStats;
      }
      _upcoming = results[1] as List<Appointment>;
      final fetchedDay = results[2] as List<Appointment>;
      _dayAppointments = _appointmentRepository == null
          ? _upcoming.where((item) => _sameDay(item.startAt, _selectedDay)).toList()
          : fetchedDay;
      _revenueSeries = results[3] as List<RevenuePoint>;

      // Report analytics is heavy and not required for the initial dashboard paint.
      // Fetch it in the background so it cannot block first render / dismiss loading.
      unawaited(_loadAnalytics().then((_) {
        if (generation == _loadGeneration) notifyListeners();
      }));
    } catch (error) {
      if (generation != _loadGeneration) return;
      _error = true;
      _failure = AppFailure.from(error, fallback: AppErrorKind.fetch);
    } finally {
      if (generation == _loadGeneration) {
        _loading = false;
        _activeLoadPeriod = null;
        _activeLoadFuture = null;
        notifyListeners();
      }
    }
  }

  Future<void> _loadAnalytics() async {
    final generation = ++_analyticsGeneration;
    final filter = _analyticsFilter;
    _analyticsError = false;
    try {
      final today = JalaliDate.today();
      final analytics = await _repository.fetchReportAnalytics(
        range: ReportDateRange.custom(today.addDays(-29), today),
        filter: filter);
      if (generation != _analyticsGeneration) return;
      _analytics = analytics;
    } catch (_) {
      if (generation != _analyticsGeneration) return;
      _analyticsError = true;
      _analytics = null;
    }
  }

  Future<void> setAnalyticsFilter(ReportAnalyticsFilter filter) async {
    if (_analyticsFilter == filter) return;
    _analyticsFilter = filter;
    notifyListeners();
    await _loadAnalytics();
    notifyListeners();
  }

  Future<void> selectDay(DateTime day) async {
    final selected = DateTime(day.year, day.month, day.day);
    if (_sameDay(selected, _selectedDay)) return;
    _selectedDay = selected;
    final generation = ++_dayLoadGeneration;
    notifyListeners();
    try {
      final appointments = _appointmentRepository?.fetchForDay(selected) ??
          Future<List<Appointment>>.value(_upcoming.where((item) => _sameDay(item.startAt, selected)).toList());
      final result = await appointments;
      if (generation != _dayLoadGeneration) return;
      _dayAppointments = result;
      _error = false;
    } catch (_) {
      if (generation != _dayLoadGeneration) return;
      _error = true;
      _dayAppointments = const [];
    }
    if (generation == _dayLoadGeneration) notifyListeners();
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> setPeriod(StatsPeriod period) async {
    if (_period == period) return;

    _period = period;
    final generation = ++_statsGeneration;
    // The period toggle changes immediately; unrelated dashboard datasets stay untouched.
    notifyListeners();

    try {
      final stats = await _repository.fetchStats(period: period);
      if (generation != _statsGeneration || period != _period) return;
      _stats = stats;
      _error = false;
      _failure = null;
    } catch (error) {
      if (generation != _statsGeneration || period != _period) return;
      _error = true;
      _failure = AppFailure.from(error, fallback: AppErrorKind.fetch);
    } finally {
      if (generation == _statsGeneration) notifyListeners();
    }
  }

  @override
  void onDatabaseChanged() {
    // Database writes invalidate any snapshot currently being fetched.
    ++_loadGeneration;
    ++_statsGeneration;
    ++_dayLoadGeneration;
    _activeLoadPeriod = null;
    _activeLoadFuture = null;
    _refresh();
  }

  Future<void> _refresh() async => load();
}
