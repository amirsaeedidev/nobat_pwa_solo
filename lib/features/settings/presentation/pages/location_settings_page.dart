import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/feedback.dart';
import '../providers/settings_provider.dart';
import '../providers/business_settings_provider.dart';

/// Location, map, address and routing settings for the business.
class LocationSettingsPage extends StatefulWidget {
  const LocationSettingsPage({super.key});

  @override
  State<LocationSettingsPage> createState() => _LocationSettingsPageState();
}

class _LocationSettingsPageState extends State<LocationSettingsPage> {
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  final _address = TextEditingController();
  final Map<String, bool> _navigationServices = {
    'google_maps': true,
    'waze': true,
    'snapp': true,
    'tapsi': true,
    'balad': true,
    'neshan': true,
  };
  bool _prefilled = false;
  bool _saving = false;
  bool _uploadingImage = false;
  String _locationImageUrl = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    final settings = context.watch<SettingsProvider>().settings;
    if (settings == null) return;
    _prefilled = true;
    _latitude.text = settings.latitude == 0 ? '' : settings.latitude.toString();
    _longitude.text = settings.longitude == 0 ? '' : settings.longitude.toString();
    _address.text = settings.address;
    _navigationServices.addAll(settings.navigationServices);
    _locationImageUrl = settings.locationImageUrl;
  }

  @override
  void dispose() {
    _latitude.dispose();
    _longitude.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _pickLocationImage() async {
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 1800,
      );
      if (image == null || !mounted) return;
      setState(() => _uploadingImage = true);
      final bytes = await image.readAsBytes();
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        throw StateError('حجم تصویر باید حداکثر ۵ مگابایت باشد.');
      }
      final extension = image.name.contains('.')
          ? image.name.split('.').last.toLowerCase()
          : 'jpg';
      final provider = context.read<SettingsProvider>();
      final url = await provider.uploadLocationImage(bytes, extension);
      final current = provider.settings;
      if (current == null) throw StateError('اطلاعات مجموعه در دسترس نیست.');
      await provider.saveBusiness(
        current.copyWith(locationImageUrl: url),
        logTitle: 'تغییر تصویر لوکیشن',
        logDescription: 'تصویر موقعیت مجموعه بارگذاری شد.',
      );
      await context.read<BusinessSettingsProvider>().load();
      if (!mounted) return;
      setState(() => _locationImageUrl = url);
      AppToast.show(context, 'تصویر لوکیشن با موفقیت بارگذاری شد');
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'بارگذاری تصویر ناموفق بود');
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  Future<void> _openNavigator(String provider) async {
    final lat = _number(_latitude.text);
    final lng = _number(_longitude.text);
    if (lat == null || lng == null) {
      AppToast.show(context, 'ابتدا مختصات مجموعه را وارد کنید.');
      return;
    }
    final destination = '$lat,$lng';
    final urls = <String, String>{
      'google': 'https://www.google.com/maps/dir/?api=1&destination=$destination',
      'waze': 'https://waze.com/ul?ll=$destination&navigate=yes',
      'neshan': 'https://nshn.ir/$destination',
      'balad': 'https://balad.ir/?destination=$destination',
      'snapp': 'https://snapp.ir/',
      'tapsi': 'https://tapsi.ir/',
    };
    final uri = Uri.parse(urls[provider]!);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      AppToast.show(context, 'باز کردن مسیریاب ناموفق بود.');
    }
  }

  double? _number(String value) => double.tryParse(FaNum.toLatin(value.trim()).replaceAll(',', '.'));

  Future<void> _save() async {
    final lat = _number(_latitude.text);
    final lng = _number(_longitude.text);
    if (lat == null || lat < -90 || lat > 90) {
      AppToast.show(context, 'عرض جغرافیایی باید عددی بین ۹۰- تا ۹۰ باشد.');
      return;
    }
    if (lng == null || lng < -180 || lng > 180) {
      AppToast.show(context, 'طول جغرافیایی باید عددی بین ۱۸۰- تا ۱۸۰ باشد.');
      return;
    }
    final provider = context.read<SettingsProvider>();
    final current = provider.settings;
    if (current == null) {
      AppToast.show(context, 'اطلاعات مجموعه در دسترس نیست.');
      return;
    }
    setState(() => _saving = true);
    try {
      await provider.saveBusiness(
        current.copyWith(
          latitude: lat,
          longitude: lng,
          address: _address.text.trim(),
          navigationServices: Map<String, bool>.from(_navigationServices),
        ),
        logTitle: 'تغییر موقعیت و مسیریاب‌های مجموعه',
        logDescription: 'آدرس، مختصات و سرویس‌های مسیریابی مجموعه به‌روزرسانی شد.',
      );
      await context.read<BusinessSettingsProvider>().load();
      if (mounted) AppToast.show(context, 'موقعیت و مسیریاب‌ها ذخیره شدند');
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'ذخیره مختصات ناموفق بود');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _navigatorButton(String key, String label) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _openNavigator(key),
      child: SizedBox(
        width: 86,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: context.pal.surfaceAlt, borderRadius: BorderRadius.circular(14)),
              child: Image.asset('assets/icons/nav/${key == 'google' ? 'google.png' : '$key.png'}', fit: BoxFit.contain),
            ),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: context.pal.textPrimary)),
          ],
        ),
      ),
    );
  }

  Widget _navigationServiceTile(String key, String svgName, String label) {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      secondary: SizedBox(
        width: 34,
        height: 34,
        child: Image.asset(
          'assets/icons/nav/${svgName == 'tapsi' ? 'tapsi.jpeg' : '$svgName.png'}',
          fit: BoxFit.contain,
        ),
      ),
      value: _navigationServices[key] ?? true,
      onChanged: (enabled) => setState(() => _navigationServices[key] = enabled),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final settingsProvider = context.read<SettingsProvider>();
    context.select<SettingsProvider, Object?>((p) => (p.workingHours, p.holidays, p.scheduleExceptions, p.loading));
    return PageScaffold(
      title: 'لوکیشن جغرافیایی',
      subtitle: 'ثبت مختصات دقیق مجموعه',
      icon: Icons.location_on_rounded,
      showBackButton: true,
      bottomContentPadding: 150,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('تصویر لوکیشن مجموعه', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: pal.textPrimary)),
              const SizedBox(height: 8),
              Text('می‌توانید تصویر محل یا نمای بیرونی مجموعه را بارگذاری کنید.',
                style: TextStyle(fontSize: 11, color: pal.textMuted, height: 1.6)),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  height: 170,
                  width: double.infinity,
                  color: pal.surfaceAlt,
                  child: _locationImageUrl.isEmpty
                      ? Icon(Icons.add_photo_alternate_outlined, size: 42, color: pal.textMuted)
                      : Image.network(
                          _locationImageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined, size: 42, color: pal.textMuted),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              SoftButton(
                label: _uploadingImage ? 'در حال بارگذاری تصویر...' : 'آپلود تصویر لوکیشن',
                icon: Icons.upload_rounded,
                onTap: _uploadingImage || _saving || settingsProvider.settings == null ? null : _pickLocationImage,
              ),
              const SizedBox(height: 4),
              Text('PNG، JPG یا WEBP · حداکثر ۵ مگابایت',
                style: TextStyle(fontSize: 10, color: pal.textMuted)),
            ],
          )),
          const SizedBox(height: 12),
          AppCard(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('مختصات جغرافیایی', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: pal.textPrimary)),
              const SizedBox(height: 8),
              Text('آدرس دقیق و مختصات جغرافیایی مجموعه برای نمایش موقعیت در فرم رزرو استفاده می‌شود.',
                style: TextStyle(fontSize: 11, color: pal.textMuted, height: 1.6)),
              const SizedBox(height: 16),
              AppTextField(
                controller: _address,
                label: 'آدرس کامل مجموعه',
                icon: Icons.location_on_outlined,
                maxLines: 3,
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _latitude,
                label: 'عرض جغرافیایی (Latitude)',
                icon: Icons.north_rounded,
                numericFa: false,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                helper: 'مثال: 35.7219',
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _longitude,
                label: 'طول جغرافیایی (Longitude)',
                icon: Icons.east_rounded,
                numericFa: false,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                helper: 'مثال: 51.3347',
              ),
            ],
          )),
          const SizedBox(height: 12),
          AppCard(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('مسیریاب‌های فعال در فرم رزرو', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: pal.textPrimary)),
              const SizedBox(height: 6),
              Text('فقط سرویس‌هایی که روشن می‌کنید در فرم رزرو عمومی نمایش داده می‌شوند. آیکون‌ها از فایل‌های PNG اصلی assets/icons/nav استفاده می‌کنند.',
                style: TextStyle(fontSize: 11, color: pal.textMuted, height: 1.6)),
              _navigationServiceTile('google_maps', 'google', 'Google Maps'),
              _navigationServiceTile('waze', 'waze', 'Waze'),
              _navigationServiceTile('snapp', 'snapp', 'اسنپ'),
              _navigationServiceTile('tapsi', 'tapsi', 'تپسی'),
              _navigationServiceTile('balad', 'balad', 'بلد'),
              _navigationServiceTile('neshan', 'neshan', 'نشان'),
            ],
          )),
          const SizedBox(height: 12),
          AppCard(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('باز کردن موقعیت در مسیریاب‌ها', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: pal.textPrimary)),
              const SizedBox(height: 6),
              Text('پس از وارد کردن مختصات، برای بررسی موقعیت از یکی از برنامه‌ها استفاده کنید.',
                style: TextStyle(fontSize: 11, color: pal.textMuted, height: 1.6)),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.spaceAround,
                runSpacing: 12,
                spacing: 12,
                children: [
                  _navigatorButton('google', 'Google Maps'),
                  _navigatorButton('waze', 'Waze'),
                  _navigatorButton('neshan', 'نشان'),
                  _navigatorButton('balad', 'بلد'),
                  _navigatorButton('snapp', 'اسنپ'),
                  _navigatorButton('tapsi', 'تپسی'),
                ],
              ),
            ],
          )),
          const SizedBox(height: 14),
          SolidButton(
            label: 'ذخیره موقعیت و مسیریاب‌ها',
            icon: Icons.save_rounded,
            loading: _saving,
            onPressed: _saving || _uploadingImage || settingsProvider.settings == null ? null : _save,
          ),
        ],
      ),
    );
  }
}
