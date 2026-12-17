import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/business_settings.dart';
import '../models/employee.dart';
import 'business_settings_repository.dart';
import 'settings_repository.dart';

/// Supabase persistence for business identity, contact/location profile and
/// solo-salon operations (working hours, holidays, booking rules).
/// Business settings and public booking-form appearance are stored in Supabase.
class SupabaseSettingsRepository implements BusinessSettingsRepository, SettingsRepository {
  SupabaseSettingsRepository(this._client);

  final SupabaseClient _client;

  @override
  Stream<void> get authChanges =>
      _client.auth.onAuthStateChange.map<void>((_) {});

  Future<Map<String, dynamic>> _activeBusiness() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('برای دریافت تنظیمات مجموعه ابتدا وارد حساب شوید.');
    }

    final memberships = await _client
        .from('business_memberships')
        .select('business_id')
        .eq('user_id', user.id)
        .eq('is_active', true)
        .limit(2);

    if (memberships.length != 1) {
      throw StateError(
        memberships.isEmpty
            ? 'عضویت فعال برای این حساب پیدا نشد.'
            : 'این حساب به چند مجموعه فعال دسترسی دارد؛ انتخاب مجموعه لازم است.',
      );
    }

    final businessId = memberships.single['business_id'] as String?;
    if (businessId == null || businessId.isEmpty) {
      throw StateError('شناسه مجموعه در عضویت فعال معتبر نیست.');
    }

    final business = await _client
        .from('businesses')
        .select('id,name')
        .eq('id', businessId)
        .single();
    return Map<String, dynamic>.from(business);
  }

  static Map<String, dynamic> _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  static String _string(dynamic value) => value is String ? value : '';

  static Map<int, List<Shift>> _parseShifts(dynamic raw) {
    final result = <int, List<Shift>>{};
    if (raw is! Map) return result;
    for (final entry in raw.entries) {
      final day = int.tryParse(entry.key.toString());
      final value = entry.value;
      if (day == null || value is! List) continue;
      result[day] = value
          .whereType<Map>()
          .map((item) => Shift.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
    }
    return result;
  }

  static List<ScheduleException> _parseExceptions(dynamic raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((item) {
      final row = Map<String, dynamic>.from(item);
      final shifts = row['shifts'];
      return ScheduleException(
        dateKey: _string(row['date_key']),
        title: _string(row['title']),
        isClosed: row['is_closed'] as bool? ?? true,
        shifts: shifts is List
            ? shifts
                .whereType<Map>()
                .map((shift) => Shift.fromJson(Map<String, dynamic>.from(shift)))
                .toList(growable: false)
            : const [],
      );
    }).toList(growable: false);
  }

  static SmsProviderSettings _parseSmsProvider(dynamic raw) {
    final data = _asMap(raw);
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
    );
  }

  static NotificationSettings _parseNotifications(dynamic raw) {
    final data = _asMap(raw);
    if (data.isEmpty) return const NotificationSettings();
    final hours = (data['reminder_hours'] as List? ?? const [24, 2])
        .map((value) => value is num ? value.toInt() : int.tryParse(value.toString()) ?? 0)
        .where((value) => value > 0)
        .toList(growable: false);
    return NotificationSettings(
      confirmationEnabled: data['confirmation_enabled'] != false,
      reminderEnabled: data['reminder_enabled'] != false,
      cancellationEnabled: data['cancellation_enabled'] != false,
      rescheduleEnabled: data['reschedule_enabled'] != false,
      reminderHours: hours.isEmpty ? const [24, 2] : hours,
      sendToStaff: false,
    );
  }

  static BookingRules _parseRules(dynamic raw) {
    final data = _asMap(raw);
    if (data.isEmpty) return const BookingRules();
    int integer(String key, int fallback) {
      final value = data[key];
      return value is num ? value.toInt() : fallback;
    }

    bool boolean(String key, bool fallback) {
      final value = data[key];
      return value is bool ? value : fallback;
    }

    return BookingRules(
      allowOnlineBooking: boolean('allow_online_booking', true),
      allowCustomerCancel: false,
      allowReschedule: false,
      maxReschedules: integer('max_reschedules', 1),
      minHoursBeforeChange: integer('min_hours_before_change', 2),
      maxAdvanceDays: integer('max_advance_days', 30),
      requireConfirmation: boolean('require_confirmation', false),
      preventOverlap: boolean('prevent_overlap', true),
      slotIntervalMinutes: integer('slot_interval_minutes', 15),
      cancelPenaltyCount: integer('cancel_penalty_count', 3),
    );
  }

  @override
  Future<BusinessSettings> fetchSettings() async {
    final business = await _activeBusiness();
    final businessId = business['id'] as String;
    final row = await _client
        .from('business_settings')
        .select('settings')
        .eq('business_id', businessId)
        .maybeSingle();

    final data = _asMap(row?['settings']);
    final profile = _asMap(data['profile']);
    final location = _asMap(data['location']);
    final payment = _asMap(data['payment']);

    // All business identity fields come from the server. Other settings
    // categories are intentionally not loaded or defaulted from demo data.
    return BusinessSettings(
      name: _string(business['name']),
      slogan: _string(profile['slogan']),
      description: _string(profile['description']),
      phone: _string(profile['phone']),
      mobile: _string(profile['mobile']),
      email: _string(profile['email']),
      province: _string(location['province']),
      city: _string(location['city']),
      address: _string(location['address']),
      postalCode: _string(location['postal_code']),
      bankCardNumber: _string(payment['card_number']),
      bankCardHolder: _string(payment['card_holder']),
      paymentCardEnabled: payment['enabled'] == true,
      bankLogoUrl: _string(payment['bank_logo_url']),
      latitude: (location['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (location['longitude'] as num?)?.toDouble() ?? 0,
      instagram: _string(profile['instagram']),
      telegram: _string(profile['telegram']),
      whatsapp: _string(profile['whatsapp']),
      website: _string(profile['website']),
      publicSlug: _string(profile['public_slug']),
      publicFormUrl: _string(profile['public_form_url']),
      currency: _string(profile['currency']).isEmpty
          ? 'تومان'
          : _string(profile['currency']),
      logoText: _string(profile['logo_text']),
      logoUrl: _string(profile['logo_url']),
      locationImageUrl: _string(location['image_url']),
      navigationServices: {
        for (final key in const ['google_maps', 'waze', 'snapp', 'tapsi', 'balad', 'neshan'])
          key: (_asMap(location['navigation_services'])[key] as bool?) ?? true,
      },
      workingHours: _parseShifts(data['working_hours']),
      workSchedules: _parseShifts(data['work_schedules']),
      holidays: (data['holidays'] as List? ?? const [])
          .map((value) => value is num ? value.toInt() : int.tryParse(value.toString()) ?? -1)
          .where((value) => value >= 0 && value <= 6)
          .toList(growable: false),
      scheduleExceptions: _parseExceptions(data['schedule_exceptions']),
      smsProvider: _parseSmsProvider(data['sms']),
      notifications: _parseNotifications(data['notifications']),
      bookingRules: _parseRules(data['booking_rules']),
      cloudflareTurnstileEnabled: _asMap(data['security'])['turnstile_enabled'] is bool
          ? _asMap(data['security'])['turnstile_enabled'] as bool
          : true,
    );
  }

  @override
  Future<String> uploadLogo(Uint8List bytes, String extension) async {
    final business = await _activeBusiness();
    final businessId = business['id'] as String;
    final ext = extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (!['png', 'jpg', 'jpeg', 'webp'].contains(ext)) {
      throw ArgumentError('فرمت لوگو باید PNG، JPG یا WEBP باشد.');
    }
    final contentType = switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      _ => 'image/webp',
    };
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw ArgumentError('حجم لوگو باید حداکثر ۵ مگابایت باشد.');
    }
    final validSignature = switch (contentType) {
      'image/png' => bytes.length >= 8 && bytes[0] == 0x89 && bytes[1] == 0x50 &&
          bytes[2] == 0x4e && bytes[3] == 0x47 && bytes[4] == 0x0d &&
          bytes[5] == 0x0a && bytes[6] == 0x1a && bytes[7] == 0x0a,
      'image/jpeg' => bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff,
      'image/webp' => bytes.length >= 12 &&
          String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
          String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP',
      _ => false,
    };
    if (!validSignature) {
      throw ArgumentError('محتوای فایل با فرمت تصویر انتخاب‌شده مطابقت ندارد.');
    }
    final objectPath = businessId + '/logo.' + ext;
    await _client.storage.from('business-logos').uploadBinary(
      objectPath,
      bytes,
      fileOptions: FileOptions(contentType: contentType, upsert: true, cacheControl: '0'),
    );
    return _client.storage.from('business-logos').getPublicUrl(objectPath) +
        '?v=' + DateTime.now().millisecondsSinceEpoch.toString();
  }

  @override
  Future<void> deleteLogo(String publicUrl) async {
    final business = await _activeBusiness();
    final businessId = business['id'] as String;
    final uri = Uri.tryParse(publicUrl);
    if (uri == null || !uri.path.contains('/storage/v1/object/public/business-logos/')) {
      throw ArgumentError('آدرس لوگو معتبر نیست.');
    }
    final objectPath = uri.path.split('/storage/v1/object/public/business-logos/').last;
    if (!objectPath.startsWith('$businessId/') ||
        !RegExp(r'^logo\.(png|jpg|jpeg|webp)$').hasMatch(objectPath.split('/').last)) {
      throw ArgumentError('دسترسی حذف این لوگو مجاز نیست.');
    }
    await _client.storage.from('business-logos').remove([objectPath]);
  }

  @override
  Future<String> uploadBankLogo(Uint8List bytes, String extension) async {
    final business = await _activeBusiness();
    final businessId = business['id'] as String;
    final ext = extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (!['png', 'jpg', 'jpeg', 'webp'].contains(ext)) {
      throw ArgumentError('فرمت لوگوی بانک باید PNG، JPG یا WEBP باشد.');
    }
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw ArgumentError('حجم تصویر باید کمتر از ۵ مگابایت باشد.');
    }
    final contentType = switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      _ => 'image/webp',
    };
    final objectPath = '$businessId/bank-logo-${DateTime.now().microsecondsSinceEpoch}.$ext';
    await _client.storage.from('business-logos').uploadBinary(
      objectPath,
      bytes,
      fileOptions: FileOptions(contentType: contentType, upsert: false),
    );
    return _client.storage.from('business-logos').getPublicUrl(objectPath);
  }

  @override
  Future<String> uploadLocationImage(Uint8List bytes, String extension) async {
    final business = await _activeBusiness();
    final businessId = business['id'] as String;
    final ext = extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (!['png', 'jpg', 'jpeg', 'webp'].contains(ext)) {
      throw ArgumentError('فرمت تصویر باید PNG، JPG یا WEBP باشد.');
    }
    final contentType = switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      _ => 'image/webp',
    };
    final objectPath = '$businessId/location.$ext';
    await _client.storage.from('business-logos').uploadBinary(
      objectPath,
      bytes,
      fileOptions: FileOptions(contentType: contentType, upsert: true),
    );
    return _client.storage.from('business-logos').getPublicUrl(objectPath);
  }

  @override
  Future<String> fetchBookingFormTheme() async {
    final business = await _activeBusiness();
    final row = await _client
        .from('business_settings')
        .select('booking_form')
        .eq('business_id', business['id'])
        .maybeSingle();
    final form = _asMap(row?['booking_form']);
    return _string(form['theme_id']).isEmpty ? 'pastel_pink' : _string(form['theme_id']);
  }

  @override
  Future<void> saveBookingFormTheme(String themeId) async {
    const allowed = {'pastel_pink', 'cream_brown', 'purple', 'white', 'black'};
    if (!allowed.contains(themeId)) {
      throw ArgumentError('تم انتخاب‌شده معتبر نیست.');
    }
    final business = await _activeBusiness();
    final existingRow = await _client
        .from('business_settings')
        .select('booking_form')
        .eq('business_id', business['id'])
        .maybeSingle();
    final bookingForm = _asMap(existingRow?['booking_form']);
    bookingForm['theme_id'] = themeId;
    await _client.rpc('save_business_booking_form', params: {
      'p_business_id': business['id'],
      'p_booking_form': bookingForm,
    });
  }

  @override
  Future<List<String>> fetchBookingFormGallery() async {
    final business = await _activeBusiness();
    final row = await _client
        .from('business_settings')
        .select('booking_form')
        .eq('business_id', business['id'])
        .maybeSingle();
    final form = _asMap(row?['booking_form']);
    final gallery = form['gallery'];
    if (gallery is! List) return const [];
    return gallery.map((value) => value.toString()).where((value) => value.isNotEmpty).take(12).toList(growable: true);
  }

  @override
  Future<String> uploadGalleryImage(Uint8List bytes, String extension) async {
    final business = await _activeBusiness();
    final businessId = business['id'] as String;
    final ext = extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (!['png', 'jpg', 'jpeg', 'webp'].contains(ext)) {
      throw ArgumentError('فرمت تصویر باید PNG، JPG یا WEBP باشد.');
    }
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw ArgumentError('حجم هر تصویر باید کمتر از ۵ مگابایت باشد.');
    }
    final contentType = switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      _ => 'image/webp',
    };
    final objectPath = '$businessId/${DateTime.now().microsecondsSinceEpoch}.$ext';
    await _client.storage.from('business-gallery').uploadBinary(
      objectPath,
      bytes,
      fileOptions: FileOptions(contentType: contentType, upsert: false),
    );
    return objectPath;
  }

  @override
  Future<void> saveBookingFormGallery(List<String> imagePaths) async {
    if (imagePaths.length > 12 || imagePaths.any((path) => path.isEmpty || path.length > 512 || path.startsWith('http'))) {
      throw ArgumentError('گالری حداکثر می‌تواند ۱۲ تصویر معتبر داشته باشد.');
    }
    final business = await _activeBusiness();
    final row = await _client
        .from('business_settings')
        .select('booking_form')
        .eq('business_id', business['id'])
        .maybeSingle();
    final bookingForm = _asMap(row?['booking_form']);
    bookingForm['gallery'] = imagePaths;
    await _client.rpc('save_business_booking_form', params: {
      'p_business_id': business['id'],
      'p_booking_form': bookingForm,
    });
  }

  @override
  Future<void> deleteGalleryImage(String imagePath) async {
    final business = await _activeBusiness();
    if (!imagePath.startsWith('${business['id']}/')) {
      throw StateError('مسیر تصویر متعلق به این مجموعه نیست.');
    }
    await _client.storage.from('business-gallery').remove([imagePath]);
  }

  @override
  String galleryImageUrl(String imagePath) {
    if (imagePath.startsWith('https://')) return imagePath;
    return _client.storage.from('business-gallery').getPublicUrl(imagePath);
  }

  @override
  Future<void> saveSettings(BusinessSettings settings, {String? logTitle, String? logDescription}) async {
    final business = await _activeBusiness();
    await _client.rpc('save_business_profile', params: {
      'p_business_id': business['id'],
      'p_name': settings.name.trim(),
      'p_settings': {
        'profile': {
          'slogan': settings.slogan,
          'description': settings.description,
          'phone': settings.phone,
          'mobile': settings.mobile,
          'email': settings.email,
          'instagram': settings.instagram,
          'telegram': settings.telegram,
          'whatsapp': settings.whatsapp,
          'website': settings.website,
          'public_slug': settings.publicSlug,
          'public_form_url': settings.publicFormUrl,
          'currency': settings.currency,
          'logo_text': settings.logoText,
          'logo_url': settings.logoUrl,
        },
        'location': {
          'province': settings.province,
          'city': settings.city,
          'address': settings.address,
          'postal_code': settings.postalCode,
          'latitude': settings.latitude,
          'longitude': settings.longitude,
          'image_url': settings.locationImageUrl,
          'navigation_services': {
            for (final key in const ['google_maps', 'waze', 'snapp', 'tapsi', 'balad', 'neshan'])
              key: settings.navigationServices[key] ?? true,
          },
        },
        'payment': {
          'card_number': settings.bankCardNumber.replaceAll(RegExp(r'\D'), ''),
          'card_holder': settings.bankCardHolder.trim(),
          'enabled': settings.paymentCardEnabled,
          'bank_logo_url': settings.bankLogoUrl,
        },
      },
    });
  }

  /// Persists operational settings without touching profile or location JSON.
  /// This prevents stale schedule state from overwriting business identity data.
  @override
  Future<void> saveOperations(BusinessSettings settings, {String? logTitle, String? logDescription}) async {
    final business = await _activeBusiness();
    await _client.rpc('save_business_operations', params: {
      'p_business_id': business['id'],
      'p_settings': {
        'working_hours': settings.workingHours.map(
          (key, value) => MapEntry(key.toString(), value.map((shift) => shift.toJson()).toList()),
        ),
        'work_schedules': settings.workSchedules.map(
          (key, value) => MapEntry(key.toString(), value.map((shift) => shift.toJson()).toList()),
        ),
        'holidays': settings.holidays,
        'schedule_exceptions': settings.scheduleExceptions
            .map((exception) => {
                  'date_key': exception.dateKey,
                  'title': exception.title,
                  'is_closed': exception.isClosed,
                  'shifts': exception.shifts.map((shift) => shift.toJson()).toList(),
                })
            .toList(),
        'notifications': {
          'confirmation_enabled': settings.notifications.confirmationEnabled,
          'reminder_enabled': settings.notifications.reminderEnabled,
          'cancellation_enabled': settings.notifications.cancellationEnabled,
          'reschedule_enabled': settings.notifications.rescheduleEnabled,
          'reminder_hours': settings.notifications.reminderHours,
        },
        'security': {
          'turnstile_enabled': settings.cloudflareTurnstileEnabled,
        },
        'booking_rules': {
          'allow_online_booking': settings.bookingRules.allowOnlineBooking,
          'allow_customer_cancel': settings.bookingRules.allowCustomerCancel,
          'allow_reschedule': settings.bookingRules.allowReschedule,
          'max_reschedules': settings.bookingRules.maxReschedules,
          'min_hours_before_change': settings.bookingRules.minHoursBeforeChange,
          'max_advance_days': settings.bookingRules.maxAdvanceDays,
          'require_confirmation': settings.bookingRules.requireConfirmation,
          'prevent_overlap': settings.bookingRules.preventOverlap,
          'slot_interval_minutes': settings.bookingRules.slotIntervalMinutes,
          'cancel_penalty_count': settings.bookingRules.cancelPenaltyCount,
        },
      },
    });
  }
}
).hasMatch(objectPath)) {
      throw ArgumentError('دسترسی حذف این لوگو مجاز نیست.');
    }
    await _client.storage.from('business-logos').remove([objectPath]);
  }

  @override
  Future<String> uploadBankLogo(Uint8List bytes, String extension) async {
    final business = await _activeBusiness();
    final businessId = business['id'] as String;
    final ext = extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (!['png', 'jpg', 'jpeg', 'webp'].contains(ext)) {
      throw ArgumentError('فرمت لوگوی بانک باید PNG، JPG یا WEBP باشد.');
    }
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw ArgumentError('حجم تصویر باید کمتر از ۵ مگابایت باشد.');
    }
    final contentType = switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      _ => 'image/webp',
    };
    final objectPath = '$businessId/bank-logo-${DateTime.now().microsecondsSinceEpoch}.$ext';
    await _client.storage.from('business-logos').uploadBinary(
      objectPath,
      bytes,
      fileOptions: FileOptions(contentType: contentType, upsert: false),
    );
    return _client.storage.from('business-logos').getPublicUrl(objectPath);
  }

  @override
  Future<String> uploadLocationImage(Uint8List bytes, String extension) async {
    final business = await _activeBusiness();
    final businessId = business['id'] as String;
    final ext = extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (!['png', 'jpg', 'jpeg', 'webp'].contains(ext)) {
      throw ArgumentError('فرمت تصویر باید PNG، JPG یا WEBP باشد.');
    }
    final contentType = switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      _ => 'image/webp',
    };
    final objectPath = '$businessId/location.$ext';
    await _client.storage.from('business-logos').uploadBinary(
      objectPath,
      bytes,
      fileOptions: FileOptions(contentType: contentType, upsert: true),
    );
    return _client.storage.from('business-logos').getPublicUrl(objectPath);
  }

  @override
  Future<String> fetchBookingFormTheme() async {
    final business = await _activeBusiness();
    final row = await _client
        .from('business_settings')
        .select('booking_form')
        .eq('business_id', business['id'])
        .maybeSingle();
    final form = _asMap(row?['booking_form']);
    return _string(form['theme_id']).isEmpty ? 'pastel_pink' : _string(form['theme_id']);
  }

  @override
  Future<void> saveBookingFormTheme(String themeId) async {
    const allowed = {'pastel_pink', 'cream_brown', 'purple', 'white', 'black'};
    if (!allowed.contains(themeId)) {
      throw ArgumentError('تم انتخاب‌شده معتبر نیست.');
    }
    final business = await _activeBusiness();
    final existingRow = await _client
        .from('business_settings')
        .select('booking_form')
        .eq('business_id', business['id'])
        .maybeSingle();
    final bookingForm = _asMap(existingRow?['booking_form']);
    bookingForm['theme_id'] = themeId;
    await _client.rpc('save_business_booking_form', params: {
      'p_business_id': business['id'],
      'p_booking_form': bookingForm,
    });
  }

  @override
  Future<List<String>> fetchBookingFormGallery() async {
    final business = await _activeBusiness();
    final row = await _client
        .from('business_settings')
        .select('booking_form')
        .eq('business_id', business['id'])
        .maybeSingle();
    final form = _asMap(row?['booking_form']);
    final gallery = form['gallery'];
    if (gallery is! List) return const [];
    return gallery.map((value) => value.toString()).where((value) => value.isNotEmpty).take(12).toList(growable: true);
  }

  @override
  Future<String> uploadGalleryImage(Uint8List bytes, String extension) async {
    final business = await _activeBusiness();
    final businessId = business['id'] as String;
    final ext = extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (!['png', 'jpg', 'jpeg', 'webp'].contains(ext)) {
      throw ArgumentError('فرمت تصویر باید PNG، JPG یا WEBP باشد.');
    }
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw ArgumentError('حجم هر تصویر باید کمتر از ۵ مگابایت باشد.');
    }
    final contentType = switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      _ => 'image/webp',
    };
    final objectPath = '$businessId/${DateTime.now().microsecondsSinceEpoch}.$ext';
    await _client.storage.from('business-gallery').uploadBinary(
      objectPath,
      bytes,
      fileOptions: FileOptions(contentType: contentType, upsert: false),
    );
    return objectPath;
  }

  @override
  Future<void> saveBookingFormGallery(List<String> imagePaths) async {
    if (imagePaths.length > 12 || imagePaths.any((path) => path.isEmpty || path.length > 512 || path.startsWith('http'))) {
      throw ArgumentError('گالری حداکثر می‌تواند ۱۲ تصویر معتبر داشته باشد.');
    }
    final business = await _activeBusiness();
    final row = await _client
        .from('business_settings')
        .select('booking_form')
        .eq('business_id', business['id'])
        .maybeSingle();
    final bookingForm = _asMap(row?['booking_form']);
    bookingForm['gallery'] = imagePaths;
    await _client.rpc('save_business_booking_form', params: {
      'p_business_id': business['id'],
      'p_booking_form': bookingForm,
    });
  }

  @override
  Future<void> deleteGalleryImage(String imagePath) async {
    final business = await _activeBusiness();
    if (!imagePath.startsWith('${business['id']}/')) {
      throw StateError('مسیر تصویر متعلق به این مجموعه نیست.');
    }
    await _client.storage.from('business-gallery').remove([imagePath]);
  }

  @override
  String galleryImageUrl(String imagePath) {
    if (imagePath.startsWith('https://')) return imagePath;
    return _client.storage.from('business-gallery').getPublicUrl(imagePath);
  }

  @override
  Future<void> saveSettings(BusinessSettings settings, {String? logTitle, String? logDescription}) async {
    final business = await _activeBusiness();
    await _client.rpc('save_business_profile', params: {
      'p_business_id': business['id'],
      'p_name': settings.name.trim(),
      'p_settings': {
        'profile': {
          'slogan': settings.slogan,
          'description': settings.description,
          'phone': settings.phone,
          'mobile': settings.mobile,
          'email': settings.email,
          'instagram': settings.instagram,
          'telegram': settings.telegram,
          'whatsapp': settings.whatsapp,
          'website': settings.website,
          'public_slug': settings.publicSlug,
          'public_form_url': settings.publicFormUrl,
          'currency': settings.currency,
          'logo_text': settings.logoText,
          'logo_url': settings.logoUrl,
        },
        'location': {
          'province': settings.province,
          'city': settings.city,
          'address': settings.address,
          'postal_code': settings.postalCode,
          'latitude': settings.latitude,
          'longitude': settings.longitude,
          'image_url': settings.locationImageUrl,
          'navigation_services': {
            for (final key in const ['google_maps', 'waze', 'snapp', 'tapsi', 'balad', 'neshan'])
              key: settings.navigationServices[key] ?? true,
          },
        },
        'payment': {
          'card_number': settings.bankCardNumber.replaceAll(RegExp(r'\D'), ''),
          'card_holder': settings.bankCardHolder.trim(),
          'enabled': settings.paymentCardEnabled,
          'bank_logo_url': settings.bankLogoUrl,
        },
      },
    });
  }

  /// Persists operational settings without touching profile or location JSON.
  /// This prevents stale schedule state from overwriting business identity data.
  @override
  Future<void> saveOperations(BusinessSettings settings, {String? logTitle, String? logDescription}) async {
    final business = await _activeBusiness();
    await _client.rpc('save_business_operations', params: {
      'p_business_id': business['id'],
      'p_settings': {
        'working_hours': settings.workingHours.map(
          (key, value) => MapEntry(key.toString(), value.map((shift) => shift.toJson()).toList()),
        ),
        'work_schedules': settings.workSchedules.map(
          (key, value) => MapEntry(key.toString(), value.map((shift) => shift.toJson()).toList()),
        ),
        'holidays': settings.holidays,
        'schedule_exceptions': settings.scheduleExceptions
            .map((exception) => {
                  'date_key': exception.dateKey,
                  'title': exception.title,
                  'is_closed': exception.isClosed,
                  'shifts': exception.shifts.map((shift) => shift.toJson()).toList(),
                })
            .toList(),
        'notifications': {
          'confirmation_enabled': settings.notifications.confirmationEnabled,
          'reminder_enabled': settings.notifications.reminderEnabled,
          'cancellation_enabled': settings.notifications.cancellationEnabled,
          'reschedule_enabled': settings.notifications.rescheduleEnabled,
          'reminder_hours': settings.notifications.reminderHours,
        },
        'security': {
          'turnstile_enabled': settings.cloudflareTurnstileEnabled,
        },
        'booking_rules': {
          'allow_online_booking': settings.bookingRules.allowOnlineBooking,
          'allow_customer_cancel': settings.bookingRules.allowCustomerCancel,
          'allow_reschedule': settings.bookingRules.allowReschedule,
          'max_reschedules': settings.bookingRules.maxReschedules,
          'min_hours_before_change': settings.bookingRules.minHoursBeforeChange,
          'max_advance_days': settings.bookingRules.maxAdvanceDays,
          'require_confirmation': settings.bookingRules.requireConfirmation,
          'prevent_overlap': settings.bookingRules.preventOverlap,
          'slot_interval_minutes': settings.bookingRules.slotIntervalMinutes,
          'cancel_penalty_count': settings.bookingRules.cancelPenaltyCount,
        },
      },
    });
  }
}
