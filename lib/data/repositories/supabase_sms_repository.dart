import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/page_result.dart';
import '../models/business_settings.dart';
import '../models/enums.dart';
import '../models/sms_message.dart';
import 'sms_repository.dart';
import 'supabase_employee_repository.dart';

/// مرکز پیامک ابری: پیام‌ها و قالب‌ها در Supabase ذخیره می‌شوند و ارسال از
/// طریق Edge Function `send-sms` انجام می‌شود. در نبود پیکربندی واقعی پنل،
/// خطای واقعی برگردانده می‌شود و موفقیت جعلی ثبت نمی‌شود.
class SupabaseSmsRepository implements SmsRepository {
  SupabaseSmsRepository(this._client, this._scope);

  final SupabaseClient _client;
  final SupabaseEmployeeTenantScope _scope;

  Future<String> get _businessId => _scope.businessId;

  static SmsStatus _statusFromDb(String value) => switch (value) {
        'sent' => SmsStatus.sent,
        'delivered' => SmsStatus.delivered,
        'failed' => SmsStatus.failed,
        _ => SmsStatus.pending,
      };

  SmsMessage _mapMessage(Map<String, dynamic> row) => SmsMessage(
        id: row['id'].toString(),
        recipientName: row['recipient_name']?.toString() ?? '',
        phone: row['phone']?.toString() ?? '',
        templateKey: row['template_key']?.toString() ?? 'custom',
        templateLabel: row['template_label']?.toString() ?? 'پیام دلخواه',
        content: row['content']?.toString() ?? '',
        status: _statusFromDb(row['status']?.toString() ?? 'pending'),
        createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
        sentAt: DateTime.tryParse(row['sent_at']?.toString() ?? '')?.toLocal(),
        deliveredAt: DateTime.tryParse(row['delivered_at']?.toString() ?? '')?.toLocal(),
        error: row['error']?.toString(),
        cost: (row['cost'] as num?)?.toInt() ?? 0,
      );

  SmsTemplate _mapTemplate(Map<String, dynamic> row) => SmsTemplate(
        key: row['template_key']?.toString() ?? '',
        label: row['label']?.toString() ?? '',
        body: row['body']?.toString() ?? '',
        isEnabled: row['is_enabled'] != false,
        hoursBefore: (row['hours_before'] as num?)?.toInt(),
        patternCode: row['pattern_code']?.toString(),
        patternVariables: (row['pattern_variables'] as List? ?? const [])
            .map((value) => value.toString())
            .toList(growable: false),
      );

  static SmsProviderSettings _providerFrom(Map<String, dynamic> settings) {
    final raw = settings['sms'];
    final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    String text(String key) => data[key]?.toString() ?? '';
    final status = switch (data['status']?.toString()) {
      'connected' => SmsConnectionStatus.connected,
      'failed' => SmsConnectionStatus.failed,
      'testing' => SmsConnectionStatus.testing,
      _ => SmsConnectionStatus.notConfigured,
    };
    return SmsProviderSettings(
      providerName: text('provider_name'),
      apiKey: text('api_key'),
      username: text('username'),
      password: text('password'),
      senderNumber: text('sender_number'),
      endpoint: text('endpoint'),
      isEnabled: data['is_enabled'] == true,
      status: status,
      credit: (data['credit'] as num?)?.toInt() ?? 0,
      lastCheckedAt: DateTime.tryParse(text('last_checked_at')),
      patternMode: data['pattern_mode'] != false,
    );
  }

  Map<String, dynamic> _notificationsToJson(NotificationSettings settings) => {
        'confirmation_enabled': settings.confirmationEnabled,
        'reminder_enabled': settings.reminderEnabled,
        'cancellation_enabled': settings.cancellationEnabled,
        'reschedule_enabled': settings.rescheduleEnabled,
        'reminder_hours': settings.reminderHours,
      };

  Future<void> _saveOperations(Map<String, dynamic> payload) async {
    final businessId = await _businessId;
    await _client.rpc('save_business_operations', params: {
      'p_business_id': businessId,
      'p_settings': payload,
    });
  }

  @override
  Future<PageResult<SmsMessage>> fetchMessages({
    String query = '',
    SmsStatus? status,
    int page = 1,
    int pageSize = 8,
  }) async {
    final businessId = await _businessId;
    final rows = await _client
        .from('sms_messages')
        .select(
          'id, recipient_name, phone, template_key, template_label, content, status, error, cost, created_at, sent_at, delivered_at',
        )
        .eq('business_id', businessId)
        .order('created_at', ascending: false)
        .limit(500);
    final q = query.trim();
    final filtered = rows
        .map((row) => _mapMessage(Map<String, dynamic>.from(row)))
        .where((message) {
          if (status != null && message.status != status) return false;
          if (q.isEmpty) return true;
          return message.recipientName.contains(q) ||
              message.phone.contains(q) ||
              message.content.contains(q);
        })
        .toList(growable: false);
    final start = (page - 1) * pageSize;
    if (start >= filtered.length) {
      return PageResult(items: const [], total: filtered.length, page: page, pageSize: pageSize);
    }
    final end = (start + pageSize).clamp(0, filtered.length);
    return PageResult(
      items: filtered.sublist(start, end),
      total: filtered.length,
      page: page,
      pageSize: pageSize,
    );
  }

  @override
  Future<SmsStats> fetchStats() async {
    final businessId = await _businessId;
    final rows = await _client
        .from('sms_messages')
        .select('status')
        .eq('business_id', businessId)
        .limit(1000);
    var total = 0;
    var delivered = 0;
    var sent = 0;
    var pending = 0;
    var failed = 0;
    for (final row in rows) {
      total++;
      switch (row['status']?.toString()) {
        case 'delivered':
          delivered++;
        case 'sent':
          sent++;
        case 'failed':
          failed++;
        default:
          pending++;
      }
    }
    final provider = await fetchProviderSettings();
    return SmsStats(
      total: total,
      delivered: delivered,
      sent: sent,
      pending: pending,
      failed: failed,
      credit: provider.credit,
    );
  }

  @override
  Future<List<SmsTemplate>> fetchTemplates() async {
    final businessId = await _businessId;
    try {
      await _client.rpc('ensure_sms_templates', params: {'p_business_id': businessId});
    } catch (_) {
      // The migration may not be applied yet; listing still works.
    }
    final rows = await _client
        .from('sms_templates')
        .select('template_key, label, body, is_enabled, hours_before, pattern_code, pattern_variables, sort_order')
        .eq('business_id', businessId)
        .order('sort_order', ascending: true);
    return rows.map((row) => _mapTemplate(Map<String, dynamic>.from(row))).toList(growable: false);
  }

  @override
  Future<SmsProviderSettings> fetchProviderSettings() async {
    final response = await _client.functions.invoke('sms-secrets', body: {
      'business_id': await _businessId,
      'action': 'get',
    });
    final data = response.data;
    final payload = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    if (response.status >= 400 || payload['error'] != null) {
      throw StateError('دریافت امن تنظیمات پنل پیامک ممکن نشد.');
    }
    final raw = payload['provider'];
    final provider = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final result = _providerFrom({'sms': provider});
    final endpoint = result.providerName.contains('ملی')
        ? 'https://rest.payamak-panel.com'
        : result.providerName.contains('کاوه')
            ? 'https://api.kavenegar.com/v1'
            : '';
    return result.copyWith(endpoint: endpoint);
  }

  @override
  Future<void> updateTemplate(SmsTemplate template) async {
    final businessId = await _businessId;
    await _client.from('sms_templates').upsert({
      'business_id': businessId,
      'template_key': template.key,
      'label': template.label,
      'body': template.body,
      'is_enabled': template.isEnabled,
      'hours_before': template.hoursBefore,
      'pattern_code': template.patternCode,
      'pattern_variables': template.patternVariables,
    }, onConflict: 'business_id,template_key');
  }

  @override
  Future<void> updateProviderSettings(SmsProviderSettings settings) async {
    final response = await _client.functions.invoke('sms-secrets', body: {
      'business_id': await _businessId,
      'action': 'save',
      'provider_name': settings.providerName,
      'api_key': settings.apiKey,
      'username': settings.username,
      'password': settings.password,
      'sender_number': settings.senderNumber,
      'is_enabled': settings.isEnabled,
      'pattern_mode': settings.patternMode,
      'status': settings.status.name,
      'credit': settings.credit,
      'last_checked_at': settings.lastCheckedAt?.toUtc().toIso8601String(),
    });
    final data = response.data;
    final payload = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    if (response.status >= 400 || payload['error'] != null) {
      throw StateError('ذخیره امن اطلاعات پنل پیامک ممکن نشد.');
    }
  }

  @override
  Future<NotificationSettings> fetchNotifications() async {
    final businessId = await _businessId;
    final row = await _client
        .from('business_settings')
        .select('settings')
        .eq('business_id', businessId)
        .maybeSingle();
    final root = row?['settings'];
    final settings = root is Map ? Map<String, dynamic>.from(root) : <String, dynamic>{};
    final raw = settings['notifications'];
    final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final hours = data['reminder_hours'] is List
        ? (data['reminder_hours'] as List)
            .map((value) => value is num ? value.toInt() : int.tryParse(value.toString()))
            .whereType<int>()
            .where((value) => value > 0 && value <= 720)
            .toSet()
            .toList()
        : const [24, 2];
    hours.sort((a, b) => b.compareTo(a));
    return NotificationSettings(
      confirmationEnabled: data['confirmation_enabled'] != false,
      reminderEnabled: data['reminder_enabled'] != false,
      cancellationEnabled: data['cancellation_enabled'] != false,
      rescheduleEnabled: data['reschedule_enabled'] != false,
      reminderHours: hours,
      sendToStaff: data['send_to_staff'] == true,
    );
  }

  @override
  Future<void> updateNotifications(NotificationSettings notifications) async {
    await _saveOperations({'notifications': _notificationsToJson(notifications)});
  }

  @override
  Future<SmsMessage> sendMock({
    required String recipientName,
    required String phone,
    required String templateKey,
    required String templateLabel,
    required String content,
    String? appointmentId,
    String? patternCode,
    List<String> variables = const [],
  }) async {
    final businessId = await _businessId;
    final response = await _client.functions.invoke(
      'send-sms',
      body: {
        'business_id': businessId,
        'recipient_name': recipientName,
        'phone': phone,
        'template_key': templateKey,
        'template_label': templateLabel,
        'content': content,
        'appointment_id': appointmentId,
        'pattern_code': patternCode,
        'variables': variables,
        'idempotency_key': 'sms-${DateTime.now().microsecondsSinceEpoch}',
      },
    );
    final data = response.data;
    final payload = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    final message = payload['message'];
    if (message is Map) {
      return _mapMessage(Map<String, dynamic>.from(message));
    }
    if (payload['error'] != null) {
      throw StateError(_errorLabel(payload['error'].toString()));
    }
    throw StateError('ارسال پیامک انجام نشد؛ پاسخ سرویس‌دهنده نامعتبر بود.');
  }

  String _errorLabel(String code) => switch (code) {
        'sms_provider_not_configured' => 'پنل پیامک فعال یا پیکربندی نشده است؛ کلید و نام کاربری را در تنظیمات بررسی کنید.',
        'notification_disabled' => 'ارسال این نوع پیامک در تنظیمات اطلاع‌رسانی غیرفعال است.',
        'notification_settings_unavailable' => 'تنظیمات اطلاع‌رسانی از سامانه دریافت نشد؛ دوباره تلاش کنید.',
        'sms_send_failed' => 'سرویس‌دهنده پیامک درخواست را نپذیرفت؛ جزئیات در تاریخچه پیام‌ها ثبت شد.',
        'auth_required' => 'برای ارسال پیامک باید وارد حساب شوید.',
        'forbidden' => 'حساب شما مجوز ارسال این پیامک را ندارد.',
        'appointment_not_found' => 'نوبت مرتبط با این پیامک پیدا نشد.',
        'recipient_mismatch' => 'شماره گیرنده با شماره ثبت‌شده برای نوبت مطابقت ندارد.',
        'sms_template_unavailable' => 'قالب پیامک وجود ندارد یا غیرفعال است.',
        'sms_pattern_not_configured' => 'برای این قالب هنوز BodyID ثبت نشده است.',
        'sms_pattern_not_approved' => 'این الگو هنوز در پنل ملی‌پیامک تأیید نشده است.',
        'sms_pattern_variables_mismatch' => 'تعداد یا ترتیب متغیرهای قالب با الگوی پنل یکسان نیست.',
        'pattern_status_unavailable' => 'وضعیت تأیید الگو از پنل ملی‌پیامک دریافت نشد.',
        'pattern_mode_required' => 'برای ملی‌پیامک باید حالت ارسال پترن فعال باشد.',
        'provider_not_melipayamak' => 'برای مدیریت الگوها، ملی‌پیامک را به‌عنوان سرویس‌دهنده انتخاب کنید.',
        'credentials_missing' => 'نام کاربری و API Key ملی‌پیامک را در تنظیمات وارد کنید.',
        'melipayamak_unreachable' => 'اتصال به سامانه ملی‌پیامک برقرار نشد؛ شبکه را بررسی کنید.',
        _ => 'ارسال پیامک ناموفق بود.',
      };

  /// فراخوانی تابع مدیریت الگوهای ملی‌پیامک و برگرداندن پاسخ.
  Future<Map<String, dynamic>> _invokeMelipayamak(Map<String, dynamic> body) async {
    final businessId = await _businessId;
    final response = await _client.functions.invoke(
      'melipayamak',
      body: {'business_id': businessId, ...body},
    );
    final data = response.data;
    final payload = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    if (response.status >= 400 || payload['error'] != null) {
      final message = payload['message']?.toString() ?? _errorLabel(payload['error']?.toString() ?? '');
      throw StateError(message);
    }
    return payload;
  }

  @override
  Future<List<MelipayamakBody>> fetchProviderBodies({String keyword = ''}) async {
    final payload = await _invokeMelipayamak({
      'action': 'bodies',
      'keyword': keyword,
      'status': -1,
    });
    final rows = payload['bodies'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((row) => MelipayamakBody.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  @override
  Future<void> addProviderBody({required String title, required String body}) async {
    await _invokeMelipayamak({'action': 'addBody', 'title': title, 'body': body});
  }

  @override
  Future<void> deleteProviderBody(int bodyId) async {
    await _invokeMelipayamak({'action': 'deleteBody', 'bodyId': bodyId});
  }

  @override
  Future<int> refreshDeliveryStatuses() async {
    final businessId = await _businessId;
    final rows = await _client
        .from('sms_messages')
        .select('id, provider_message_id')
        .eq('business_id', businessId)
        .eq('status', 'sent')
        .not('provider_message_id', 'is', null)
        .order('created_at', ascending: false)
        .limit(20);
    final recIds = rows
        .map((row) => row['provider_message_id']?.toString() ?? '')
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    if (recIds.isEmpty) return 0;
    final payload = await _invokeMelipayamak({
      'action': 'deliveries',
      'rec_ids': recIds,
    });
    final statuses = payload['statuses'];
    if (statuses is! List) return 0;
    final idByRecId = {
      for (final row in rows) row['provider_message_id']?.toString() ?? '': row['id'].toString(),
    };
    var updated = 0;
    for (final raw in statuses.whereType<Map>()) {
      final item = Map<String, dynamic>.from(raw);
      final recId = item['rec_id']?.toString() ?? '';
      final messageId = idByRecId[recId];
      final status = item['status']?.toString() ?? 'unknown';
      if (messageId == null || status == 'unknown') continue;
      final update = <String, dynamic>{'status': status};
      if (status == 'delivered') update['delivered_at'] = DateTime.now().toUtc().toIso8601String();
      if (status == 'failed') update['error'] = item['message']?.toString() ?? 'ارسال ناموفق بود.';
      await _client.from('sms_messages').update(update).eq('id', messageId);
      updated++;
    }
    return updated;
  }

  @override
  Future<SmsConnectionStatus> testConnection(SmsProviderSettings settings) async {
    if (!settings.isConfigured) return SmsConnectionStatus.notConfigured;
    if (settings.isMelipayamak) {
      try {
        final payload = await _invokeMelipayamak({'action': 'test'});
        return payload['connected'] == true
            ? SmsConnectionStatus.connected
            : SmsConnectionStatus.failed;
      } catch (_) {
        return SmsConnectionStatus.failed;
      }
    }
    if (settings.endpoint.trim().isEmpty || settings.apiKey.trim().isEmpty) {
      return SmsConnectionStatus.notConfigured;
    }
    try {
      final response = await _client.functions.invoke(
        'send-sms',
        body: {
          'business_id': await _businessId,
          'test_connection': true,
        },
      );
      final data = response.data;
      final payload = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
      return payload['connected'] == true
          ? SmsConnectionStatus.connected
          : SmsConnectionStatus.failed;
    } catch (_) {
      return SmsConnectionStatus.failed;
    }
  }
}
