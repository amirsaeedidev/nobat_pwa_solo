import 'enums.dart';

/// پیامک ارسال‌شده — جدول sms_messages.
class SmsMessage {
  const SmsMessage({
    required this.id,
    required this.recipientName,
    required this.phone,
    required this.templateKey,
    required this.templateLabel,
    required this.content,
    required this.status,
    required this.createdAt,
    this.sentAt,
    this.deliveredAt,
    this.error,
    this.appointmentId,
    this.cost = 1,
  });

  final String id;
  final String recipientName;
  final String phone;
  final String templateKey;
  final String templateLabel;
  final String content;
  final SmsStatus status;
  final DateTime createdAt;
  final DateTime? sentAt;
  final DateTime? deliveredAt;
  final String? error;
  final String? appointmentId;
  final int cost;

  SmsMessage copyWith({
    String? id,
    String? recipientName,
    String? phone,
    String? templateKey,
    String? templateLabel,
    String? content,
    SmsStatus? status,
    DateTime? createdAt,
    DateTime? sentAt,
    DateTime? deliveredAt,
    String? error,
    String? appointmentId,
    int? cost,
  }) {
    return SmsMessage(
      id: id ?? this.id,
      recipientName: recipientName ?? this.recipientName,
      phone: phone ?? this.phone,
      templateKey: templateKey ?? this.templateKey,
      templateLabel: templateLabel ?? this.templateLabel,
      content: content ?? this.content,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      sentAt: sentAt ?? this.sentAt,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      error: error ?? this.error,
      appointmentId: appointmentId ?? this.appointmentId,
      cost: cost ?? this.cost,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'recipient_name': recipientName,
        'phone': phone,
        'template_key': templateKey,
        'template_label': templateLabel,
        'content': content,
        'status': status.key,
        'created_at': createdAt.toUtc().toIso8601String(),
        'sent_at': sentAt?.toUtc().toIso8601String(),
        'delivered_at': deliveredAt?.toUtc().toIso8601String(),
        'error': error,
        'appointment_id': appointmentId,
        'cost': cost,
      };

  factory SmsMessage.fromJson(Map<String, dynamic> json) => SmsMessage(
        id: json['id'] as String,
        recipientName: json['recipient_name'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        templateKey: json['template_key'] as String? ?? 'custom',
        templateLabel: json['template_label'] as String? ?? 'پیامک',
        content: json['content'] as String? ?? '',
        status: SmsStatus.fromKey(json['status'] as String? ?? 'pending'),
        createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
        sentAt: json['sent_at'] == null ? null : DateTime.tryParse(json['sent_at'] as String)?.toLocal(),
        deliveredAt: json['delivered_at'] == null ? null : DateTime.tryParse(json['delivered_at'] as String)?.toLocal(),
        error: json['error'] as String?,
        appointmentId: json['appointment_id'] as String?,
        cost: (json['cost'] as num?)?.toInt() ?? 1,
      );
}

/// قالب پیامک قابل ویرایش با متغیرهای پویا.
class SmsTemplate {
  const SmsTemplate({
    required this.key,
    required this.label,
    required this.body,
    this.isEnabled = true,
    this.hoursBefore,
    this.patternCode,
    this.patternVariables = const [],
  });

  final String key;
  final String label;
  final String body;
  final bool isEnabled;
  final int? hoursBefore;
  /// کد الگوی خدماتی ملی‌پیامک (BodyID) برای ارسال در حالت پترن.
  final String? patternCode;
  /// نام متغیرهای برنامه به ترتیب {0}، {1}، … در متن الگوی ملی‌پیامک.
  final List<String> patternVariables;

  bool get hasPattern => (patternCode ?? '').trim().isNotEmpty;

  SmsTemplate copyWith({
    String? label,
    String? body,
    bool? isEnabled,
    int? hoursBefore,
    String? patternCode,
    bool clearPatternCode = false,
    List<String>? patternVariables,
  }) => SmsTemplate(
        key: key,
        label: label ?? this.label,
        body: body ?? this.body,
        isEnabled: isEnabled ?? this.isEnabled,
        hoursBefore: hoursBefore ?? this.hoursBefore,
        patternCode: clearPatternCode ? null : (patternCode ?? this.patternCode),
        patternVariables: patternVariables ?? this.patternVariables,
      );

  static const List<String> placeholders = [
    '{نام مشتری}',
    '{نام خدمت}',
    '{تاریخ نوبت}',
    '{ساعت نوبت}',
    '{کد پیگیری}',
    '{نام مجموعه}',
    '{تاریخ قبلی}',
    '{ساعت قبلی}',
    '{تاریخ جدید}',
    '{ساعت جدید}',
  ];

  /// ترتیب پیش‌فرض مقادیر برای هر پترن پیشنهادی؛ اندیس‌ها دقیقاً با {0}..{n} منطبق‌اند.
  static const Map<String, List<String>> defaultPatternVariables = {
    'booking_received': ['{نام مشتری}', '{نام خدمت}', '{تاریخ نوبت}', '{ساعت نوبت}', '{کد پیگیری}', '{نام مجموعه}'],
    'confirmation': ['{نام مشتری}', '{نام خدمت}', '{تاریخ نوبت}', '{ساعت نوبت}', '{کد پیگیری}', '{نام مجموعه}'],
    'reminder': ['{نام مشتری}', '{نام خدمت}', '{ساعت نوبت}', '{تاریخ نوبت}', '{نام مجموعه}'],
    'reminder-12h': ['{نام مشتری}', '{نام خدمت}', '{ساعت نوبت}', '{تاریخ نوبت}', '{نام مجموعه}'],
    'reminder-2h': ['{نام مشتری}', '{نام خدمت}', '{ساعت نوبت}', '{نام مجموعه}'],
    'cancellation': ['{نام مشتری}', '{نام خدمت}', '{تاریخ نوبت}', '{ساعت نوبت}', '{نام مجموعه}'],
    'reschedule': ['{نام مشتری}', '{نام خدمت}', '{تاریخ قبلی}', '{ساعت قبلی}', '{تاریخ جدید}', '{ساعت جدید}', '{نام مجموعه}'],
    'rejection': ['{نام مشتری}', '{نام خدمت}', '{تاریخ نوبت}', '{ساعت نوبت}', '{نام مجموعه}'],
    'receipt_approved': ['{نام مشتری}', '{نام خدمت}', '{کد پیگیری}', '{نام مجموعه}'],
    'receipt_rejected': ['{نام مشتری}', '{نام خدمت}', '{کد پیگیری}', '{نام مجموعه}'],
    'no_show': ['{نام مشتری}', '{نام خدمت}', '{تاریخ نوبت}', '{ساعت نوبت}', '{نام مجموعه}'],
  };

  static List<String> defaultsFor(String key, int count) =>
      (defaultPatternVariables[key] ?? placeholders).take(count).toList(growable: false);
}

/// الگوی خدماتی ثبت‌شده در پنل ملی‌پیامک.
class MelipayamakBody {
  const MelipayamakBody({
    required this.bodyId,
    required this.title,
    required this.body,
    this.status = 0,
    this.description = '',
    this.insertDate,
  });

  final int bodyId;
  final String title;
  final String body;
  final int status;
  final String description;
  final DateTime? insertDate;

  String get statusLabel => switch (status) {
        0 => 'در انتظار تأیید',
        1 => 'تأییدشده',
        2 => 'ردشده',
        3 => 'ویرایش‌شده و در انتظار تأیید',
        4 => 'نیاز به ویرایش',
        5 => 'حذف‌شده',
        6 => 'ردشده توسط مدیر',
        _ => 'نامشخص',
      };

  bool get isApproved => status == 1;

  factory MelipayamakBody.fromJson(Map<String, dynamic> json) => MelipayamakBody(
        bodyId: (json['body_id'] as num?)?.toInt() ?? 0,
        title: json['title']?.toString() ?? '',
        body: json['body']?.toString() ?? '',
        status: (json['status'] as num?)?.toInt() ?? 0,
        description: json['description']?.toString() ?? '',
        insertDate: DateTime.tryParse(json['insert_date']?.toString() ?? ''),
      );
}

/// گزارش آماری پیامک‌ها.
class SmsStats {
  const SmsStats({
    required this.total,
    required this.delivered,
    required this.sent,
    required this.pending,
    required this.failed,
    required this.credit,
  });

  final int total;
  final int delivered;
  final int sent;
  final int pending;
  final int failed;
  final int credit;

  double get deliveryRate => total == 0 ? 0 : delivered / total * 100;

  double get failureRate => total == 0 ? 0 : failed / total * 100;
}
