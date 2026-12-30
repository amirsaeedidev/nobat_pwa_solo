import '../../../../core/providers/db_bound_provider.dart';
import '../../../../data/mock/app_database.dart';
import '../../../../data/models/activity_log.dart';
import '../../../../data/models/enums.dart';
import '../../../../data/repositories/activity_repository.dart';
import '../../../../data/repositories/operations_repository.dart';

/// گزارش فعالیت‌ها با فیلتر نوع و جست‌وجو.
class ActivityProvider extends DbBoundProvider {
  ActivityProvider(this._repository, AppDatabase db)
      : _operations = OperationsRepository(db), super(db) {
    load();
  }

  final ActivityRepository _repository;
  final OperationsRepository _operations;

  List<ActivityLog> _logs = const [];
  List<ActivityLog> _recent = const [];
  ActivityType? _type;
  String _query = '';
  bool _loading = true;
  int _loadGeneration = 0;
  String? _activeLoadKey;
  Future<void>? _activeLoadFuture;
  bool _undoing = false;

  List<ActivityLog> get logs => _logs;
  List<ActivityLog> get recent => _recent;
  ActivityType? get type => _type;
  String get query => _query;
  bool get loading => _loading;

  Future<void> load() {
    final key = '${_type?.name ?? 'all'}|$_query';
    if (_activeLoadKey == key && _activeLoadFuture != null) {
      return _activeLoadFuture!;
    }
    final generation = ++_loadGeneration;
    _activeLoadKey = key;
    final future = _performLoad(generation);
    _activeLoadFuture = future;
    return future;
  }

  Future<void> _performLoad(int generation) async {
    _loading = true;
    notifyListeners();
    try {
      final logs = await _repository.fetchLogs(type: _type, query: _query);
      final recent = await _repository.fetchRecent(limit: 6);
      if (generation != _loadGeneration) return;
      _logs = logs;
      _recent = recent;
    } catch (_) {
      if (generation != _loadGeneration) return;
      _logs = db.activityLogs.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _recent = _logs.take(6).toList();
    } finally {
      if (generation == _loadGeneration) {
        _loading = false;
        _activeLoadKey = null;
        _activeLoadFuture = null;
        notifyListeners();
      }
    }
  }

  @override
  void onDatabaseChanged() {
    // Undo reloads after its mutation; other writes invalidate the in-flight snapshot.
    if (_undoing) return;
    ++_loadGeneration;
    _activeLoadKey = null;
    _activeLoadFuture = null;
    _refresh();
  }

  Future<void> _refresh() async => load();

  void filterType(ActivityType? type) {
    _type = type;
    load();
  }

  bool canUndo(ActivityLog log) {
    if (!log.isReversible) return false;
    if (_repository is MockActivityRepository) return _operations.canUndo(log.id);
    return true;
  }

  Future<bool> undo(ActivityLog log) async {
    _undoing = true;
    try {
      final result = await _operations.undo(log.id);
      if (result) await load();
      return result;
    } finally {
      _undoing = false;
    }
  }
  void search(String query) {
    _query = query;
    load();
  }
}
