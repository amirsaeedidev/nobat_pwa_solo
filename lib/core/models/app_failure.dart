import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum AppErrorKind {
  connection,
  fetch,
  save,
  validation,
  access,
  server,
  unknown,
}

@immutable
class AppFailure implements Exception {
  const AppFailure(this.kind, {this.message, this.cause, this.retryable});

  final AppErrorKind kind;
  final String? message;
  final Object? cause;
  final bool? retryable;

  bool get canRetry => retryable ?? (kind == AppErrorKind.connection || kind == AppErrorKind.fetch || kind == AppErrorKind.server);

  String get persianMessage => message ?? switch (kind) {
    AppErrorKind.connection => 'ارتباط با سرور برقرار نشد. اطلاعات ذخیره‌شده روی دستگاه در دسترس است.',
    AppErrorKind.fetch => 'دریافت اطلاعات با مشکل روبه‌رو شد. دوباره تلاش کنید.',
    AppErrorKind.save => 'ذخیره تغییرات انجام نشد. اطلاعات واردشده را بررسی کنید.',
    AppErrorKind.validation => 'اطلاعات واردشده معتبر نیست. موارد مشخص‌شده را اصلاح کنید.',
    AppErrorKind.access => 'شما اجازه دسترسی به این بخش یا انجام این عملیات را ندارید.',
    AppErrorKind.server => 'سرور موقتاً پاسخ‌گو نیست. کمی بعد دوباره تلاش کنید.',
    AppErrorKind.unknown => 'عملیات با مشکل روبه‌رو شد. دوباره تلاش کنید.',
  };

  static Future<T> guard<T>(
    Future<T> Function() operation, {
    AppErrorKind fallback = AppErrorKind.unknown,
  }) async {
    try {
      return await operation();
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(AppFailure.from(error, fallback: fallback), stackTrace);
    }
  }

  factory AppFailure.from(Object error, {AppErrorKind fallback = AppErrorKind.unknown}) {
    if (error is AppFailure) return error;
    if (error is PostgrestException) {
      return AppFailure(fallback, message: FaError.message(error), cause: error, retryable: false);
    }
    final value = error.toString().toLowerCase();
    if (value.contains('socket') || value.contains('network') || value.contains('connection') || value.contains('offline')) {
      return AppFailure(AppErrorKind.connection, cause: error);
    }
    if (value.contains('permission') || value.contains('unauthorized') || value.contains('forbidden') || value.contains('row-level security')) {
      return AppFailure(AppErrorKind.access, cause: error, retryable: false);
    }
    if (value.contains('validation') || value.contains('invalid')) {
      return AppFailure(AppErrorKind.validation, cause: error, retryable: false);
    }
    if (value.contains('500') || value.contains('502') || value.contains('503') || value.contains('server')) {
      return AppFailure(AppErrorKind.server, cause: error);
    }
    return AppFailure(fallback, cause: error);
  }

  @override
  String toString() => persianMessage;
}


/// ترجمه خطاهای فنی به پیام فارسی خوانا برای UI.
///
/// تمام خطاهای Supabase (PostgREST/Auth/Functions)، خطاهای شبکه و کدهای
/// دامنه‌ای RPCها به پیام فارسی قابل‌فهم تبدیل می‌شوند و هیچ متن خام انگلیسی
/// به کاربر نمایش داده نمی‌شود.
class FaError {
  const FaError._();

  static const _generic = 'عملیات با مشکل روبه‌رو شد. دوباره تلاش کنید.';

  static bool _hasPersian(String value) => RegExp(r'[\u0600-\u06FF]').hasMatch(value);

  static String message(Object? error, {String? fallback}) {
    final resolvedFallback = fallback ?? _generic;
    if (error == null) return resolvedFallback;
    if (error is AppFailure) return error.persianMessage;

    if (error is PostgrestException) return _postgrest(error);
    if (error is AuthException) return _auth(error);
    if (error is FunctionException) return _function(error);

    final raw = error.toString();
    final code = _domainCode(raw);
    if (code != null) return _domain(code);

    final lower = raw.toLowerCase();
    if (lower.contains('socket') ||
        lower.contains('network') ||
        lower.contains('connection') ||
        lower.contains('clientexception') ||
        lower.contains('timeout') ||
        lower.contains('failed host lookup')) {
      return 'ارتباط با سرور برقرار نشد؛ اتصال اینترنت را بررسی و دوباره تلاش کنید.';
    }
    if (lower.contains('jwt') || lower.contains('session') || lower.contains('refresh token')) {
      return 'نشست شما منقضی شده است؛ دوباره وارد شوید.';
    }
    if (lower.contains('unauthorized') || lower.contains('forbidden') || lower.contains('42501') || lower.contains('row-level security')) {
      return 'شما اجازه انجام این عملیات را ندارید.';
    }

    // پیام‌های فارسی ساخته‌شده در لایه Repository دست‌نخورده نمایش داده می‌شوند.
    final cleaned = raw.replaceFirst(RegExp(r'^(StateError|Exception|FormatException|ArgumentError):\s*'), '').trim();
    if (cleaned.isNotEmpty && _hasPersian(cleaned)) return cleaned;
    return resolvedFallback;
  }

  static String _postgrest(PostgrestException error) {
    final code = error.code ?? '';
    final text = error.message.toLowerCase();
    return switch (code) {
      '42501' => 'شما اجازه انجام این عملیات را ندارید.',
      '23505' => 'این مورد قبلاً ثبت شده است (رکورد تکراری).',
      '23503' => 'رکورد مرتبط پیدا نشد؛ ابتدا اطلاعات وابسته را کامل کنید.',
      '23514' || '22023' => 'اطلاعات واردشده با قوانین سامانه سازگار نیست.',
      '23P01' => 'این زمان هم‌اکنون رزرو شده است؛ زمان دیگری انتخاب کنید.',
      'P0001' => text.contains('overlap') || text.contains('conflict') || text.contains('appointment_time_conflict') || text.contains('slot_conflict')
          ? 'این ساعت با نوبت دیگری تداخل دارد؛ لطفاً زمان دیگری انتخاب کنید.'
          : 'امکان انجام عملیات وجود ندارد؛ اطلاعات واردشده را بررسی کنید.',
      'P0002' => 'رکورد موردنظر پیدا نشد.',
      _ => text.contains('no rows') || text.contains('0 rows')
          ? 'رکورد موردنظر پیدا نشد.'
          : 'خطا در ارتباط با پایگاه‌داده؛ دوباره تلاش کنید.',
    };
  }

  static String _auth(AuthException error) {
    final code = error.statusCode;
    final text = error.message.toLowerCase();
    if (code == '400' || text.contains('invalid')) return 'ایمیل یا رمز عبور نادرست است.';
    if (code == '422') return 'ایمیل معتبر نیست یا رمز عبور کوتاه است.';
    if (code == '429') return 'تلاش‌های زیاد؛ کمی بعد دوباره امتحان کنید.';
    if (text.contains('email not confirmed')) return 'ایمیل شما تأیید نشده است؛ با مدیر سامانه تماس بگیرید.';
    if (text.contains('session') || text.contains('refresh')) return 'نشست شما منقضی شده است؛ دوباره وارد شوید.';
    return 'ورود به حساب انجام نشد؛ اطلاعات ورود را بررسی کنید.';
  }

  static String _function(FunctionException error) {
    if (error.status == 404) {
      return 'سرویس موردنظر روی سرور مستقر نشده است؛ با پشتیبانی تماس بگیرید.';
    }
    final details = error.details;
    if (details is Map) {
      final code = details['error']?.toString();
      if (code != null) return _domain(code);
      final message = details['message']?.toString();
      if (message != null && _hasPersian(message)) return message;
    }
    if (error.status == 401 || error.status == 403) return 'دسترسی لازم برای این عملیات وجود ندارد.';
    if (error.status == 409) return 'امکان انجام این عملیات در وضعیت فعلی وجود ندارد.';
    if (error.status == 429) return 'تعداد درخواست‌ها زیاد است؛ کمی بعد دوباره تلاش کنید.';
    return 'سرویس ابری پاسخ نداد؛ دوباره تلاش کنید.';
  }

  static String? _domainCode(String raw) {
    for (final code in _domainMessages.keys) {
      if (raw.contains(code)) return code;
    }
    return null;
  }

  static String _domain(String code) => _domainMessages[code] ?? _generic;

  static const Map<String, String> _domainMessages = {
    'AUTH_REQUIRED': 'برای انجام این عملیات باید وارد حساب شوید.',
    'APPOINTMENT_TIME_CONFLICT': 'این زمان هم‌اکنون رزرو شده است؛ زمان دیگری انتخاب کنید.',
    'APPOINTMENT_OVERLAP': 'این ساعت با نوبت دیگری تداخل دارد؛ لطفاً زمان دیگری انتخاب کنید.',
    'appointment_time_conflict': 'این زمان هم‌اکنون رزرو شده است؛ زمان دیگری انتخاب کنید.',
    'slot_conflict': 'این زمان هم‌اکنون رزرو شده است؛ زمان دیگری انتخاب کنید.',
    'slot_unavailable': 'این زمان دیگر قابل رزرو نیست؛ زمان دیگری انتخاب کنید.',
    'OUTSIDE_EMPLOYEE_WORKING_HOURS': 'این زمان خارج از ساعات کاری آرایشگاه است.',
    'OUTSIDE_EXCEPTION_WORKING_HOURS': 'این زمان خارج از ساعات کاری این روز است.',
    'EMPLOYEE_NOT_AVAILABLE_ON_DATE': 'آرایشگاه در این تاریخ تعطیل است.',
    'BUSINESS_WEEKLY_HOLIDAY': 'آرایشگاه در این روز تعطیل است.',
    'business_closed': 'آرایشگاه در این روز تعطیل است.',
    'SERVICE_NOT_AVAILABLE_FOR_EMPLOYEE': 'خدمت انتخاب‌شده قابل ارائه نیست.',
    'service_not_found': 'خدمت انتخاب‌شده پیدا نشد یا غیرفعال شده است.',
    'service_inactive': 'خدمت انتخاب‌شده غیرفعال است.',
    'APPOINTMENT_REQUIRES_SERVICES': 'حداقل یک خدمت انتخاب کنید.',
    'APPOINTMENT_NOT_FOUND': 'نوبت موردنظر پیدا نشد.',
    'APPOINTMENT_CREATE_FORBIDDEN': 'اجازه ثبت نوبت برای حساب فعلی وجود ندارد.',
    'APPOINTMENT_UPDATE_FORBIDDEN': 'اجازه ویرایش این نوبت وجود ندارد.',
    'INVALID_APPOINTMENT_STATUS': 'وضعیت نوبت معتبر نیست.',
    'FINANCE_AMOUNT_INVALID': 'مبلغ واردشده معتبر نیست.',
    'FINANCE_MANAGE_FORBIDDEN': 'دسترسی لازم برای عملیات مالی وجود ندارد.',
    'FINANCE_IDEMPOTENCY_KEY_REQUIRED': 'کلید یکتای عملیات مالی الزامی است.',
    'FINANCE_IDEMPOTENCY_KEY_REUSED': 'این سند مالی قبلاً با اطلاعات متفاوت ثبت شده است.',
    'FINANCE_RECEIPT_EXCEEDS_BALANCE': 'مبلغ دریافت از مانده قابل دریافت بیشتر است.',
    'FINANCE_APPOINTMENT_NOT_FOUND': 'نوبت مرتبط با این سند پیدا نشد.',
    'FINANCE_CUSTOMER_NOT_FOUND': 'مشتری مرتبط با این سند پیدا نشد.',
    'FINANCE_EXPENSE_CATEGORY_INVALID': 'دسته‌بندی هزینه معتبر نیست.',
    'FINANCE_EXPENSE_DESCRIPTION_REQUIRED': 'توضیح هزینه الزامی است.',
    'FINANCE_EXPENSE_DATE_REQUIRED': 'تاریخ هزینه الزامی است.',
    'FINANCE_EXPENSE_NOT_FOUND': 'هزینه موردنظر پیدا نشد.',
    'FINANCE_REVERSAL_REASON_REQUIRED': 'دلیل اصلاح/برگشت سند الزامی است.',
    'FINANCE_PAYMENT_METHOD_INVALID': 'روش پرداخت معتبر نیست.',
    'sms_provider_not_configured': 'پنل پیامک فعال یا پیکربندی نشده است؛ مشخصات پنل را در تنظیمات وارد کنید.',
    'sms_send_failed': 'سرویس‌دهنده پیامک درخواست را نپذیرفت؛ علت در تاریخچه پیامک ثبت شد.',
    'provider_not_melipayamak': 'سرویس‌دهنده فعلی ملی‌پیامک نیست؛ برای مدیریت الگوها ملی‌پیامک را انتخاب کنید.',
    'credentials_missing': 'نام کاربری و API Key پنل را در تنظیمات وارد کنید.',
    'melipayamak_unreachable': 'اتصال به سامانه ملی‌پیامک برقرار نشد؛ شبکه را بررسی کنید.',
    'melipayamak_error': 'سامانه ملی‌پیامک خطا برگرداند؛ جزئیات را بررسی کنید.',
    'rate_limit_exceeded': 'تعداد درخواست‌ها زیاد است؛ کمی بعد دوباره تلاش کنید.',
    'public_booking_not_found': 'صفحه رزرو این مجموعه در دسترس نیست.',
    'date_out_of_booking_range': 'این تاریخ خارج از بازه مجاز رزرو است.',
    'booking_not_found': 'نوبتی با این مشخصات پیدا نشد.',
    'cancel_not_allowed': 'لغو این نوبت در حال حاضر ممکن نیست.',
    'reschedule_not_allowed': 'جابه‌جایی این نوبت در حال حاضر ممکن نیست.',
    'invalid_phone': 'شماره تماس واردشده معتبر نیست.',
    'invalid_name': 'نام واردشده معتبر نیست.',
    'settings_not_found': 'تنظیمات مجموعه پیدا نشد؛ پروفایل آرایشگاه را تکمیل کنید.',
    'online_booking_disabled': 'رزرو آنلاین در حال حاضر غیرفعال است.',
    'duplicate': 'این مورد قبلاً ثبت شده است.',
  };
}
