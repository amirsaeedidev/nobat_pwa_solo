import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/providers/db_bound_provider.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../data/mock/app_database.dart';
import '../../../../data/models/business_settings.dart';
import '../../../../data/models/employee.dart';
import '../../../../data/repositories/settings_repository.dart';

/// تنظیمات ظاهری و اطلاعات مجموعه.
class SettingsProvider extends DbBoundProvider {
  SettingsProvider(this._repository, AppDatabase db) : super(db) {
    load();
  }

  final SettingsRepository _repository;

  BusinessSettings? _settings;
  bool _loading = true;
  String _paletteId = 'purple';
  String _formThemeId = 'purple';
  bool _saving = false;

  BusinessSettings? get settings => _settings;
  bool get loading => _loading;
  bool get saving => _saving;
  AppPalette get palette => AppPalette.byId(_paletteId);
  AppFormTheme get formTheme => AppFormTheme.byId(_formThemeId);
  Color get formAccentColor => formTheme.accent;
  String get formThemeId => _formThemeId;
  String get paletteId => _paletteId;
  String get ownerName {
    final metadata = SupabaseService.client?.auth.currentUser?.userMetadata;
    final name = metadata?['full_name']?.toString().trim() ?? '';
    return name.isEmpty ? 'مالک آرایشگاه' : name;
  }
  String get ownerRole => 'مالک آرایشگاه';

  BookingRules get rules => _settings?.bookingRules ?? const BookingRules();
  Map<int, List<Shift>> get workingHours => _settings?.workingHours ?? const {};
  List<int> get holidays => _settings?.holidays ?? const [];
  List<ScheduleException> get scheduleExceptions => _settings?.scheduleExceptions ?? const [];
  SmsProviderSettings get smsProvider => _settings?.smsProvider ?? const SmsProviderSettings();
  NotificationSettings get notifications => _settings?.notifications ?? const NotificationSettings();

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      _paletteId = AppPalette.byId(prefs.getString('datetime_palette') ?? 'purple').id;
      _formThemeId = AppFormTheme.byId(prefs.getString('datetime_form_theme') ?? 'purple').id;
      _settings = await _repository.fetchSettings();
    } catch (error, stackTrace) {
      debugPrint('Supabase settings load failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _settings = null;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  @override
  void onDatabaseChanged() {
    // Business settings are server-authoritative; never replace them with local state.
  }

  Future<void> setPalette(String id) async {
    _paletteId = AppPalette.byId(id).id;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('datetime_palette', _paletteId);
  }

  Future<void> setFormTheme(String id) async {
    _formThemeId = AppFormTheme.byId(id).id;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('datetime_form_theme', _formThemeId);
  }

  Future<String> uploadLocationImage(Uint8List bytes, String extension) =>
      _repository.uploadLocationImage(bytes, extension);

  Future<void> saveBusiness(BusinessSettings settings, {String? logTitle, String? logDescription}) async {
    _saving = true;
    notifyListeners();
    try {
      await _repository.saveSettings(settings, logTitle: logTitle, logDescription: logDescription);
      _settings = await _repository.fetchSettings();
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  Future<void> updateRules(BookingRules rules) async {
    final current = _settings;
    if (current == null) return;
    await _repository.saveSettings(
      current.copyWith(bookingRules: rules),
      logTitle: 'تغییر قواعد رزرو',
      logDescription: 'قواعد لغو و جابه‌جایی نوبت به‌روزرسانی شد.',
    );
    _settings = await _repository.fetchSettings();
    notifyListeners();
  }

  Future<void> updateNotifications(NotificationSettings notifications) async {
    final current = _settings;
    if (current == null) return;
    await _repository.saveSettings(
      current.copyWith(notifications: notifications),
      logTitle: 'تغییر تنظیمات اطلاع‌رسانی',
      logDescription: 'تنظیمات پیامک‌های خودکار به‌روزرسانی شد.',
    );
    _settings = await _repository.fetchSettings();
    notifyListeners();
  }

  Future<void> updateWorkingHours(Map<int, List<Shift>> hours, {List<int>? holidays}) async {
    final current = _settings;
    if (current == null) throw StateError('تنظیمات مجموعه از Supabase بارگذاری نشده است.');

    // Reject invalid and overlapping shifts before writing to the server.
    for (final entry in hours.entries) {
      if (entry.key < 0 || entry.key > 6) {
        throw ArgumentError('روز هفته برای ساعت کاری معتبر نیست.');
      }
      final shifts = [...entry.value]
        ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
      for (var index = 0; index < shifts.length; index++) {
        final shift = shifts[index];
        bool validTime(String value) {
          final parts = value.split(':');
          if (parts.length != 2) return false;
          final hour = int.tryParse(parts[0]);
          final minute = int.tryParse(parts[1]);
          return hour != null && minute != null &&
              hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59 &&
              parts[0].length == 2 && parts[1].length == 2;
        }
        if (!validTime(shift.start) || !validTime(shift.end) ||
            shift.startMinutes >= shift.endMinutes) {
          throw ArgumentError('بازه ساعت کاری معتبر نیست؛ ساعت پایان باید بعد از شروع باشد.');
        }
        if (index > 0 && shifts[index - 1].endMinutes > shift.startMinutes) {
          throw ArgumentError('شیفت‌های ساعت کاری نباید با یکدیگر هم‌پوشانی داشته باشند.');
        }
      }
    }
    final selectedHolidays = holidays ?? current.holidays;
    if (selectedHolidays.any((day) => day < 0 || day > 6)) {
      throw ArgumentError('روز تعطیل انتخاب‌شده معتبر نیست.');
    }

    await _repository.saveSettings(
      current.copyWith(
        workingHours: hours,
        workSchedules: hours,
        holidays: selectedHolidays,
      ),
      logTitle: 'تغییر ساعت کاری',
      logDescription: 'شیفت‌های کاری و روزهای تعطیل به‌روزرسانی شد.',
    );

    // Verify persistence by reading the schedule back from Supabase.
    final saved = await _repository.fetchSettings();
    for (var day = 0; day < 7; day++) {
      final expected = hours[day] ?? const <Shift>[];
      final actual = saved.workingHours[day] ?? const <Shift>[];
      if (expected.length != actual.length) {
        throw StateError('ساعت کاری ذخیره شد اما هنگام بازخوانی با مقدار ثبت‌شده مطابقت ندارد. دوباره تلاش کنید.');
      }
      for (var index = 0; index < expected.length; index++) {
        if (expected[index].start != actual[index].start ||
            expected[index].end != actual[index].end) {
          throw StateError('ساعت کاری ذخیره شد اما هنگام بازخوانی با مقدار ثبت‌شده مطابقت ندارد. دوباره تلاش کنید.');
        }
      }
    }
    _settings = saved;
    notifyListeners();
  }
  Future<void> updateScheduleExceptions(List<ScheduleException> exceptions) async {
    final current = _settings;
    if (current == null) throw StateError('تنظیمات مجموعه از Supabase بارگذاری نشده است.');
    await _repository.saveSettings(current.copyWith(scheduleExceptions: List.unmodifiable(exceptions)), logTitle: 'تغییر محدودیت‌های تقویم', logDescription: 'تعطیلات و ساعات ویژه تاریخ‌دار به‌روزرسانی شد.');
    _settings = await _repository.fetchSettings();
    notifyListeners();
  }

  Future<void> updateProvider(SmsProviderSettings provider, {String? logTitle, String? logDescription}) async {
    final current = _settings;
    if (current == null) return;
    await _repository.saveSettings(
      current.copyWith(smsProvider: provider),
      logTitle: logTitle ?? 'به‌روزرسانی پنل پیامک',
      logDescription: logDescription ?? 'تنظیمات پنل پیامک ذخیره شد.',
    );
    _settings = db.settings;
    notifyListeners();
  }
}
);
        if (!validTime.hasMatch(shift.start) ||
            !validTime.hasMatch(shift.end) ||
            shift.startMinutes >= shift.endMinutes) {
          throw ArgumentError('بازه ساعت کاری باید معتبر باشد و ساعت پایان بعد از شروع باشد.');
        }
        if (index > 0 && shifts[index - 1].endMinutes > shift.startMinutes) {
          throw ArgumentError('شیفت‌های ساعت کاری نباید با یکدیگر هم‌پوشانی داشته باشند.');
        }
      }
    }
    final selectedHolidays = holidays ?? current.holidays;
    if (selectedHolidays.any((day) => day < 0 || day > 6)) {
      throw ArgumentError('روز تعطیل انتخاب‌شده معتبر نیست.');
    }

    await _repository.saveSettings(
      current.copyWith(
        workingHours: hours,
        workSchedules: hours,
        holidays: selectedHolidays,
      ),
      logTitle: 'تغییر ساعت کاری',
      logDescription: 'شیفت‌های کاری و روزهای تعطیل به‌روزرسانی شد.',
    );

    // Read-after-write verification prevents the UI from reporting success
    // when the server did not persist the schedule.
    final saved = await _repository.fetchSettings();
    for (var day = 0; day < 7; day++) {
      final expected = hours[day] ?? const <Shift>[];
      final actual = saved.workingHours[day] ?? const <Shift>[];
      if (expected.length != actual.length) {
        throw StateError('ساعت کاری ذخیره شد اما هنگام بازخوانی با مقدار ثبت‌شده مطابقت ندارد. دوباره تلاش کنید.');
      }
      for (var index = 0; index < expected.length; index++) {
        if (expected[index].start != actual[index].start ||
            expected[index].end != actual[index].end) {
          throw StateError('ساعت کاری ذخیره شد اما هنگام بازخوانی با مقدار ثبت‌شده مطابقت ندارد. دوباره تلاش کنید.');
        }
      }
    }
    _settings = saved;
    notifyListeners();
  }

  Future<void> updateScheduleExceptions(List<ScheduleException> exceptions) async {
    final current = _settings;
    if (current == null) throw StateError('تنظیمات مجموعه از Supabase بارگذاری نشده است.');
    await _repository.saveSettings(current.copyWith(scheduleExceptions: List.unmodifiable(exceptions)), logTitle: 'تغییر محدودیت‌های تقویم', logDescription: 'تعطیلات و ساعات ویژه تاریخ‌دار به‌روزرسانی شد.');
    _settings = await _repository.fetchSettings();
    notifyListeners();
  }

  Future<void> updateProvider(SmsProviderSettings provider, {String? logTitle, String? logDescription}) async {
    final current = _settings;
    if (current == null) return;
    await _repository.saveSettings(
      current.copyWith(smsProvider: provider),
      logTitle: logTitle ?? 'به‌روزرسانی پنل پیامک',
      logDescription: logDescription ?? 'تنظیمات پنل پیامک ذخیره شد.',
    );
    _settings = db.settings;
    notifyListeners();
  }
}
