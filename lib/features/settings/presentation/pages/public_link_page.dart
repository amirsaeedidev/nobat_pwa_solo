import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../providers/settings_provider.dart';

/// تنظیم شناسه اتصال فرم رزرو مستقلی که روی Cloudflare میزبانی می‌شود.
class PublicLinkPage extends StatefulWidget {
  const PublicLinkPage({super.key});

  @override
  State<PublicLinkPage> createState() => _PublicLinkPageState();
}

class _PublicLinkPageState extends State<PublicLinkPage> {
  final _slug = TextEditingController();
  bool _prefilled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    _slug.text = context.read<SettingsProvider>().settings?.publicSlug ?? '';
  }

  @override
  void dispose() {
    _slug.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsProvider>();
    context.select<SettingsProvider, Object?>((p) => (p.settings, p.loading));
    final business = settings.settings;
    final pal = context.pal;

    return PageScaffold(
      title: 'اتصال فرم Cloudflare',
      subtitle: 'فرم رزرو مشتریان خارج از اپلیکیشن میزبانی می‌شود',
      icon: Icons.cloud_outlined,
      showBackButton: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'فرم رزرو مشتریان از این پس به‌صورت مستقل روی Cloudflare قرار می‌گیرد. '
                  'این شناسه برای اتصال درخواست‌های فرم خارجی به اطلاعات همین سالن استفاده می‌شود.',
                  style: TextStyle(fontSize: 12, color: pal.textSecondary, height: 1.9),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _slug,
                  label: 'شناسه سالن (slug)',
                  icon: Icons.tag_rounded,
                  helper: 'فقط حروف لاتین، عدد و خط تیره',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                SolidButton(
                  label: 'ذخیره شناسه اتصال',
                  icon: Icons.save_rounded,
                  height: 46,
                  onPressed: () async {
                    if (business == null) return;
                    final value = _slug.text.trim();
                    if (value.isEmpty || !RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(value)) {
                      AppToast.show(context, 'شناسه باید فقط شامل حروف لاتین، عدد و خط تیره باشد.', success: false);
                      return;
                    }
                    await settings.saveBusiness(
                      business.copyWith(publicSlug: value),
                      logTitle: 'تغییر شناسه اتصال فرم خارجی',
                      logDescription: 'شناسه اتصال فرم رزرو Cloudflare به‌روزرسانی شد.',
                    );
                    if (context.mounted) AppToast.show(context, 'شناسه اتصال ذخیره شد');
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, color: pal.primaryBright, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'هیچ فرم رزرو عمومی در این اپلیکیشن اجرا نمی‌شود. رابط مشتری روی Cloudflare ساخته خواهد شد؛ '
                    'ثبت نوبت همچنان از طریق API موجود Supabase انجام می‌شود.',
                    style: TextStyle(fontSize: 11, color: pal.textMuted, height: 1.9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
