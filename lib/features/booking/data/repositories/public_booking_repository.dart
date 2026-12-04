import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/runtime_tenant_config.dart';
import '../../../../data/models/appointment.dart';
import '../../../../data/models/enums.dart';
import '../../../../data/models/service.dart';

/// Public, read-only data source for the customer booking page.
/// This repository never reads tenant tables directly from the browser; the
/// `public-booking` edge function performs every lookup and mutation with the
/// server-side service role and returns only public fields.
abstract interface class PublicBookingRepository {
  Future<PublicBookingCatalog> fetchCatalog();

  Future<PublicBookingAvailability> fetchAvailability({
    required String serviceId,
    required DateTime date,
  });

  Future<Appointment> createBooking({
    required Service service,
    required DateTime startAt,
    required String name,
    required String phone,
    String note = '',
  });

  Future<List<Appointment>> lookup({required String phone});

  Future<List<Appointment>> lookupByReference({required String reference});

  Future<void> cancel({
    required String reference,
    required String phone,
    String reason = 'لغو توسط مشتری',
  });

  Future<void> reschedule({
    required String reference,
    required String phone,
    required DateTime newStart,
  });
}

class PublicBookingCatalog {
  const PublicBookingCatalog({
    required this.businessName,
    required this.services,
    this.slotIntervalMinutes = 30,
    this.maxAdvanceDays = 30,
  });

  final String businessName;
  final List<Service> services;
  final int slotIntervalMinutes;
  final int maxAdvanceDays;

  factory PublicBookingCatalog.fromJson(Map<String, dynamic> json) {
    final rawBusiness = _asMap(json['business']);
    final rawServices = json['services'];
    if (rawServices is! List) {
      throw const FormatException('ساختار کاتالوگ رزرو معتبر نیست.');
    }

    final services = rawServices
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .map((item) {
          return Service(
            id: _requiredText(item['id'], 'شناسه خدمت'),
            title: _requiredText(item['title'], 'عنوان خدمت'),
            description: item['description'] as String? ?? '',
            price: _number(item['price_toman']),
            durationMinutes: _integer(item['duration_minutes'], 30),
            prepMinutes: _integer(item['prep_minutes'], 0),
            bufferMinutes: _integer(item['buffer_minutes'], 0),
            imageUrl: item['image_url'] as String?,
            isActive: true,
            employeeIds: const [],
            category: item['category'] as String? ?? 'عمومی',
            advanceDays: _integer(item['advance_days'], 30),
            requiresConfirmation: item['requires_confirmation'] as bool? ?? false,
            maxPerDay: item['max_per_day'] == null ? null : _integer(item['max_per_day'], 0),
          );
        })
        .toList(growable: false);

    return PublicBookingCatalog(
      businessName: rawBusiness['name'] as String? ?? '',
      services: services,
      slotIntervalMinutes: _integer(json['slot_interval_minutes'], 30).clamp(5, 120),
      maxAdvanceDays: _integer(json['max_advance_days'], 30).clamp(1, 120),
    );
  }
}

class PublicBookingAvailability {
  const PublicBookingAvailability({
    required this.slots,
    required this.durationMinutes,
    required this.price,
    required this.slotIntervalMinutes,
  });

  final List<PublicBookingSlot> slots;
  final int durationMinutes;
  final num price;
  final int slotIntervalMinutes;

  factory PublicBookingAvailability.fromJson(Map<String, dynamic> json) {
    final rawSlots = json['slots'];
    if (rawSlots is! List) {
      throw const FormatException('ساختار ظرفیت نوبت معتبر نیست.');
    }
    return PublicBookingAvailability(
      slots: rawSlots.whereType<Map>().map((item) {
        final row = Map<String, dynamic>.from(item);
        final startsAt = DateTime.tryParse(_requiredText(row['starts_at'], 'زمان نوبت'));
        if (startsAt == null) throw const FormatException('زمان نوبت معتبر نیست.');
        return PublicBookingSlot(
          startsAt: startsAt.toLocal(),
          isAvailable: row['is_available'] == true,
          reason: row['reason'] as String?,
        );
      }).toList(growable: false),
      durationMinutes: _integer(json['duration_minutes'], 0),
      price: _number(json['price_toman']),
      slotIntervalMinutes: _integer(json['slot_interval_minutes'], 30).clamp(5, 120),
    );
  }
}

class PublicBookingSlot {
  const PublicBookingSlot({
    required this.startsAt,
    required this.isAvailable,
    this.reason,
  });

  final DateTime startsAt;
  final bool isAvailable;
  final String? reason;
}

class SupabasePublicBookingRepository implements PublicBookingRepository {
  SupabasePublicBookingRepository(this._client, this._config) {
    if (_config.publicSlug.trim().isEmpty) {
      throw ArgumentError('نشانی عمومی (slug) برای رزرو آنلاین الزامی است.');
    }
  }

  final SupabaseClient _client;
  final RuntimeTenantConfig _config;

  Map<String, dynamic> _queryBase(String action) => {
        'action': action,
        'slug': _config.publicSlug.trim(),
      };

  Future<Map<String, dynamic>> _invoke(
    Map<String, dynamic> query, {
    Map<String, dynamic>? body,
  }) async {
    final response = await _client.functions.invoke(
      'public-booking',
      method: body == null ? HttpMethod.get : HttpMethod.post,
      queryParameters: query.map((key, value) => MapEntry(key, value.toString())),
      body: body,
      abortSignal: Future<void>.delayed(const Duration(seconds: 15)),
    );
    final data = response.data;
    if (response.status < 200 || response.status >= 300 || data is! Map) {
      throw const FormatException('دریافت اطلاعات رزرو از سرور ممکن نشد.');
    }
    final result = Map<String, dynamic>.from(data);
    if (result['error'] is String) {
      throw FormatException(_publicError(result['error'] as String));
    }
    return result;
  }

  @override
  Future<PublicBookingCatalog> fetchCatalog() async {
    final result = await _invoke(_queryBase('catalog'));
    return PublicBookingCatalog.fromJson(result);
  }

  @override
  Future<PublicBookingAvailability> fetchAvailability({
    required String serviceId,
    required DateTime date,
  }) async {
    final result = await _invoke({
      ..._queryBase('slots'),
      'service_id': serviceId,
      'date': _dateOnly(date),
    });
    return PublicBookingAvailability.fromJson(result);
  }

  @override
  Future<Appointment> createBooking({
    required Service service,
    required DateTime startAt,
    required String name,
    required String phone,
    String note = '',
  }) async {
    final result = await _invoke(_queryBase('book'), body: {
      'service_id': service.id,
      'starts_at': startAt.toUtc().toIso8601String(),
      'name': name.trim(),
      'phone': phone.trim(),
      'note': note.trim(),
    });
    final booking = _asMap(result['appointment']);
    return _appointmentFromJson(booking, service: service);
  }

  @override
  Future<List<Appointment>> lookup({required String phone}) async {
    final result = await _invoke({..._queryBase('lookup'), 'phone': phone.trim()});
    return _appointmentsFromJson(result['appointments']);
  }

  @override
  Future<List<Appointment>> lookupByReference({required String reference}) async {
    final result = await _invoke({..._queryBase('lookup'), 'reference': reference.trim()});
    return _appointmentsFromJson(result['appointments']);
  }

  @override
  Future<void> cancel({
    required String reference,
    required String phone,
    String reason = 'لغو توسط مشتری',
  }) async {
    await _invoke(_queryBase('cancel'), body: {
      'reference': reference.trim(),
      'phone': phone.trim(),
      'reason': reason,
    });
  }

  @override
  Future<void> reschedule({
    required String reference,
    required String phone,
    required DateTime newStart,
  }) async {
    await _invoke(_queryBase('reschedule'), body: {
      'reference': reference.trim(),
      'phone': phone.trim(),
      'starts_at': newStart.toUtc().toIso8601String(),
    });
  }

  List<Appointment> _appointmentsFromJson(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => _appointmentFromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false);
  }

  Appointment _appointmentFromJson(Map<String, dynamic> json, {Service? service}) {
    final startsAt = DateTime.tryParse(_requiredText(json['starts_at'], 'زمان نوبت'));
    if (startsAt == null) throw const FormatException('زمان نوبت معتبر نیست.');
    final status = switch (json['status']) {
      'confirmed' => AppointmentStatus.confirmed,
      'completed' => AppointmentStatus.completed,
      'cancelled' => AppointmentStatus.cancelled,
      'rejected' => AppointmentStatus.rejected,
      'no_show' => AppointmentStatus.noShow,
      _ => AppointmentStatus.pending,
    };
    final serviceTitle = json['service_title'] as String? ?? service?.title ?? 'خدمت';
    final serviceId = json['service_id'] as String? ?? service?.id ?? '';
    return Appointment(
      id: json['id'] as String? ?? '',
      reference: _requiredText(json['reference'], 'کد پیگیری'),
      customerId: json['customer_id'] as String? ?? '',
      customerName: json['customer_name'] as String? ?? '',
      customerPhone: json['customer_phone'] as String? ?? '',
      serviceIds: serviceId.isEmpty ? const [] : [serviceId],
      serviceName: serviceTitle,
      employeeId: '',
      employeeName: '',
      startAt: startsAt.toLocal(),
      durationMinutes: _integer(json['duration_minutes'], service?.durationMinutes ?? 30),
      status: status,
      note: json['note'] as String? ?? '',
      price: _number(json['price_toman']),
      rescheduleCount: _integer(json['reschedule_count'], 0),
      cancelReason: json['cancel_reason'] as String?,
    );
  }

  String _dateOnly(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  String _publicError(String code) => switch (code) {
        'rate_limit_exceeded' => 'تعداد درخواست‌ها زیاد است. کمی بعد دوباره تلاش کنید.',
        'public_booking_not_found' => 'صفحه رزرو این مجموعه در دسترس نیست.',
        'service_not_found' || 'service_inactive' => 'خدمت انتخاب‌شده دیگر قابل رزرو نیست.',
        'date_out_of_booking_range' => 'این تاریخ خارج از بازه مجاز رزرو است.',
        'slot_unavailable' || 'slot_conflict' => 'این زمان هم‌اکنون رزرو شده است. زمان دیگری انتخاب کنید.',
        'business_closed' => 'آرایشگاه در این روز تعطیل است.',
        'booking_not_found' => 'نوبتی با این مشخصات پیدا نشد.',
        'cancel_not_allowed' => 'لغو این نوبت در حال حاضر ممکن نیست.',
        'reschedule_not_allowed' => 'جابه‌جایی این نوبت در حال حاضر ممکن نیست.',
        'invalid_phone' || 'invalid_name' => 'نام یا شماره تماس وارد‌شده معتبر نیست.',
        _ => 'دریافت اطلاعات رزرو از سرور ممکن نشد.',
      };
}

Map<String, dynamic> _asMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

String _requiredText(Object? value, String field) {
  if (value is String && value.trim().isNotEmpty) return value;
  throw FormatException('$field در پاسخ سرور خالی است.');
}

num _number(Object? value) {
  if (value is num && value.isFinite) return value;
  if (value is String) return num.tryParse(value) ?? 0;
  return 0;
}

int _integer(Object? value, int fallback) =>
    value is num ? value.toInt() : int.tryParse(value?.toString() ?? '') ?? fallback;
