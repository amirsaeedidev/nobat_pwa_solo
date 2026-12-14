import '../../../../core/models/page_result.dart';
import '../../../../core/providers/db_bound_provider.dart';
import '../../../../data/mock/app_database.dart';
import '../../../../data/models/business_settings.dart';
import '../../../../data/models/enums.dart';
import '../../../../data/models/sms_message.dart';
import '../../../../data/repositories/sms_repository.dart';
import '../../../../data/repositories/supabase_sms_repository.dart';

/// مانیتورینگ پیامک، قالب‌ها و تنظیمات پنل.
class SmsProvider extends DbBoundProvider {
  SmsProvider(this._repository, AppDatabase db) : super(db) {
    load();
  }

  final SmsRepository _repository;

  PageResult<SmsMessage> _page = PageResult.empty(pageSize: 8);
  SmsStats? _stats;
  List<SmsTemplate> _templates = const [];
  SmsProviderSettings _provider = const SmsProviderSettings();
  NotificationSettings _notifications = const NotificationSettings();
  String _query = '';
  SmsStatus? _statusFilter;
  int _pageNumber = 1;
  bool _loading = true;
  bool _testing = false;
  bool _sendingTest = false;
  bool _loadingBodies = false;
  String? _error;
  List<MelipayamakBody> _bodies = const [];

  bool get isCloud => _repository is SupabaseSmsRepository;
  String? get error => _error;
  bool get loadingBodies => _loadingBodies;
  List<MelipayamakBody> get bodies => _bodies;

  PageResult<SmsMessage> get page => _page;
  List<SmsMessage> get messages => _page.items;
  SmsStats? get stats => _stats;
  List<SmsTemplate> get templates => _templates;
  SmsProviderSettings get provider => _provider;
  String get query => _query;
  SmsStatus? get statusFilter => _statusFilter;
  int get pageNumber => _pageNumber;
  bool get loading => _loading;
  bool get testing => _testing;
  bool get sendingTest => _sendingTest;

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    try {
      _error = null;
      _page = await _repository.fetchMessages(query: _query, status: _statusFilter, page: _pageNumber, pageSize: 8);
      _stats = await _repository.fetchStats();
      _templates = await _repository.fetchTemplates();
      _provider = await _repository.fetchProviderSettings();
      _notifications = await _repository.fetchNotifications();
    } catch (error) {
      _error = 'دریافت اطلاعات پیامک از سامانه ممکن نشد؛ اتصال و دسترسی حساب را بررسی کنید.';
      if (!isCloud) {
        // این حالت فقط در تست‌های محلی رخ می‌دهد؛ برنامه فقط ابری اجرا می‌شود.
        _page = PageResult(items: db.smsMessages, total: db.smsMessages.length, page: 1, pageSize: 8);
        _templates = db.smsTemplates;
        _provider = db.settings.smsProvider;
        _notifications = db.settings.notifications;
      } else {
        _page = PageResult.empty(pageSize: 8);
        _templates = const [];
        _provider = const SmsProviderSettings();
        _notifications = db.settings.notifications;
        _stats = null;
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  @override
  void onDatabaseChanged() {
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      _page = await _repository.fetchMessages(query: _query, status: _statusFilter, page: _pageNumber, pageSize: 8);
      _stats = await _repository.fetchStats();
      _templates = await _repository.fetchTemplates();
      _provider = await _repository.fetchProviderSettings();
      _notifications = await _repository.fetchNotifications();
    } catch (_) {
      // Realtime refreshes keep the previous state on transient failures.
    }
    notifyListeners();
  }

  void search(String query) {
    _query = query;
    _pageNumber = 1;
    load();
  }

  void filterStatus(SmsStatus? status) {
    _statusFilter = status;
    _pageNumber = 1;
    load();
  }

  void goToPage(int page) {
    _pageNumber = page.clamp(1, _page.totalPages == 0 ? 1 : _page.totalPages);
    load();
  }

  NotificationSettings get dbSettingsNotifications => _notifications;

  Future<void> saveNotifications(NotificationSettings settings) async {
    await _repository.updateNotifications(settings);
    _notifications = settings;
    notifyListeners();
  }

  Future<void> saveTemplate(SmsTemplate template) async {
    await _repository.updateTemplate(template);
  }

  /// دریافت الگوهای خدماتی ثبت‌شده در پنل ملی‌پیامک.
  Future<void> loadProviderBodies({String keyword = ''}) async {
    _loadingBodies = true;
    _error = null;
    notifyListeners();
    try {
      _bodies = await _repository.fetchProviderBodies(keyword: keyword);
    } catch (error) {
      _bodies = const [];
      _error = error is StateError ? error.message : 'دریافت الگوها از پنل پیامک ممکن نشد.';
    } finally {
      _loadingBodies = false;
      notifyListeners();
    }
  }

  /// درج الگوی خدماتی جدید در پنل ملی‌پیامک.
  Future<void> addProviderBody({required String title, required String body}) async {
    await _repository.addProviderBody(title: title, body: body);
    await loadProviderBodies();
  }

  /// حذف الگوی خدماتی از پنل ملی‌پیامک.
  Future<void> deleteProviderBody(int bodyId) async {
    await _repository.deleteProviderBody(bodyId);
    await loadProviderBodies();
  }

  /// به‌روزرسانی وضعیت تحویل پیام‌های ارسال‌شده از پنل.
  Future<int> refreshDeliveryStatuses() async {
    final updated = await _repository.refreshDeliveryStatuses();
    if (updated > 0) await load();
    return updated;
  }

  Future<void> saveProvider(SmsProviderSettings settings) async {
    await _repository.updateProviderSettings(settings);
    _provider = isCloud ? await _repository.fetchProviderSettings() : db.settings.smsProvider;
    notifyListeners();
  }

  Future<SmsConnectionStatus> testConnection(SmsProviderSettings settings) async {
    _testing = true;
    notifyListeners();
    try {
      final status = await _repository.testConnection(settings);
      _provider = settings.copyWith(status: status, lastCheckedAt: DateTime.now());
      await _repository.updateProviderSettings(_provider);
      return status;
    } finally {
      _testing = false;
      notifyListeners();
    }
  }

  /// مقادیر متغیرهای یک قالب بر اساس ترتیب ثبت‌شده در پنل ملی‌پیامک.
  List<String> _variablesFor(SmsTemplate template, Map<String, String> values) =>
      template.patternVariables.map((placeholder) => values[placeholder] ?? '').toList(growable: false);

  SmsTemplate? _templateByKey(String key) {
    for (final template in _templates) {
      if (template.key == key) return template;
    }
    return null;
  }

  String _renderTemplate(SmsTemplate template, Map<String, String> values) {
    var rendered = template.body;
    for (final placeholder in template.patternVariables) {
      rendered = rendered.replaceAll(placeholder, values[placeholder] ?? '');
    }
    return rendered;
  }

  bool _notificationAllows(String templateKey) => switch (templateKey) {
        'booking_received' || 'confirmation' || 'rejection' => _notifications.confirmationEnabled,
        'cancellation' => _notifications.cancellationEnabled,
        'reschedule' => _notifications.rescheduleEnabled,
        'reminder' || 'reminder-12h' || 'reminder-2h' => _notifications.reminderEnabled,
        _ => true,
      };

  /// ارسال هر نوع پیام تراکنشی با قالب و BodyID ذخیره‌شده برای همین مجموعه.
  /// اگر قالب خاموش باشد، پیامکی ارسال نمی‌شود؛ خطای ارسال هم به عملیات نوبت لطمه نمی‌زند.
  Future<SmsMessage?> sendTemplate({
    required String templateKey,
    required String recipient,
    required String phone,
    required Map<String, String> values,
    String? appointmentId,
  }) async {
    if (_loading || _templates.isEmpty) await load();
    final template = _templateByKey(templateKey);
    if (template == null || !template.isEnabled || (appointmentId != null && !_notificationAllows(templateKey))) return null;
    final usePattern = _provider.isMelipayamak && _provider.patternMode;
    if (usePattern && !template.hasPattern) {
      throw StateError('برای قالب «${template.label}» هنوز BodyID تأییدشده ثبت نشده است.');
    }
    final variables = usePattern ? _variablesFor(template, values) : const <String>[];
    if (usePattern && variables.any((value) => value.trim().isEmpty)) {
      throw StateError('یکی از مقادیر متغیرهای پترن «${template.label}» خالی است.');
    }
    return await _repository.sendMock(
      recipientName: recipient,
      phone: phone,
      templateKey: template.key,
      templateLabel: template.label,
      content: _renderTemplate(template, values),
      appointmentId: appointmentId,
      patternCode: usePattern ? template.patternCode : null,
      variables: variables,
    );
  }

  /// پیامک آزمایشی از پترن تأیید نوبت ارسال می‌شود تا BodyID و ترتیب متغیرها واقعاً تست شوند.
  Future<SmsMessage> sendTest({
    required String phone,
    required String recipient,
    String? content,
    String? patternCode,
    List<String> variables = const [],
  }) async {
    _sendingTest = true;
    notifyListeners();
    try {
      final template = _templateByKey('confirmation');
      if (_provider.isMelipayamak) {
        if (template == null || !template.hasPattern) {
          throw StateError('ابتدا الگوی تأیید نوبت را در پنل ملی‌پیامک تأیید و BodyID آن را در قالب‌ها ثبت کنید.');
        }
        final values = <String, String>{
          '{نام مشتری}': recipient,
          '{نام خدمت}': 'خدمت آزمایشی',
          '{تاریخ نوبت}': '1405/09/25',
          '{ساعت نوبت}': '10:30',
          '{کد پیگیری}': 'TEST-123',
          '{نام مجموعه}': db.settings.name,
        };
        final message = await sendTemplate(
          templateKey: 'confirmation',
          recipient: recipient,
          phone: phone,
          values: values,
        );
        if (message == null) throw StateError('قالب تأیید نوبت غیرفعال است.');
        return message;
      }
      return await _repository.sendMock(
        recipientName: recipient,
        phone: phone,
        templateKey: 'test',
        templateLabel: 'پیامک آزمایشی',
        content: content ?? 'این یک پیامک آزمایشی از سامانه ${db.settings.name} است.',
        patternCode: patternCode,
        variables: variables,
      );
    } finally {
      _sendingTest = false;
      notifyListeners();
    }
  }

  /// ارسال پیامک تأیید برای سازگاری با فراخوان‌های قدیمی.
  Future<SmsMessage> sendConfirmation({
    required String recipient,
    required String phone,
    required String content,
    required String appointmentId,
    Map<String, String> values = const {},
  }) async {
    final message = await sendTemplate(
      templateKey: 'confirmation',
      recipient: recipient,
      phone: phone,
      values: values,
      appointmentId: appointmentId,
    );
    if (message == null) throw StateError('قالب تأیید نوبت فعال نیست.');
    return message;
  }
}
