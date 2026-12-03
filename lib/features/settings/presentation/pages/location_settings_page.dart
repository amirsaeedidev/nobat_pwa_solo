import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/feedback.dart';
import '../providers/settings_provider.dart';

/// Location settings are intentionally limited to latitude and longitude.
class LocationSettingsPage extends StatefulWidget {
  const LocationSettingsPage({super.key});

  @override
  State<LocationSettingsPage> createState() => _LocationSettingsPageState();
}

class _LocationSettingsPageState extends State<LocationSettingsPage> {
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  bool _prefilled = false;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final settings = context.read<SettingsProvider>().settings;
    if (settings == null) return;
    _latitude.text = settings.latitude == 0 ? '' : settings.latitude.toString();
    _longitude.text = settings.longitude == 0 ? '' : settings.longitude.toString();
  }

  @override
  void dispose() {
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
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
        current.copyWith(latitude: lat, longitude: lng),
        logTitle: 'تغییر مختصات مجموعه',
        logDescription: 'مختصات جغرافیایی مجموعه به‌روزرسانی شد.',
      );
      if (mounted) AppToast.show(context, 'مختصات ذخیره شد');
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'ذخیره مختصات ناموفق بود');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return PageScaffold(
      title: 'لوکیشن جغرافیایی',
      subtitle: 'ثبت مختصات دقیق مجموعه',
      icon: Icons.location_on_rounded,
      showBackButton: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('مختصات جغرافیایی', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: pal.textPrimary)),
              const SizedBox(height: 8),
              Text('فقط دو مقدار عرض و طول جغرافیایی در این بخش نگهداری می‌شود.',
                style: TextStyle(fontSize: 11, color: pal.textMuted, height: 1.6)),
              const SizedBox(height: 16),
              AppTextField(
                controller: _latitude,
                label: 'عرض جغرافیایی (Latitude)',
                icon: Icons.north_rounded,
                numericFa: true,
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _longitude,
                label: 'طول جغرافیایی (Longitude)',
                icon: Icons.east_rounded,
                numericFa: true,
              ),
            ],
          )),
          const SizedBox(height: 14),
          SolidButton(
            label: 'ذخیره مختصات',
            icon: Icons.save_rounded,
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
