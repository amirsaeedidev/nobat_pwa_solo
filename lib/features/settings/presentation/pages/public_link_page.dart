import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../providers/settings_provider.dart';

/// تنظیم شناسه سالن و نشانی فرم رزرو مستقل روی هاست cPanel.
class PublicLinkPage extends StatefulWidget {
  const PublicLinkPage({super.key});

  @override
  State<PublicLinkPage> createState() => _PublicLinkPageState();
}

class _PublicLinkPageState extends State<PublicLinkPage> {
  final _slug = TextEditingController();
  final _formUrl = TextEditingController();
  bool _prefilled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final business = context.read<SettingsProvider>().settings;
    _slug.text = business?.publicSlug ?? '';
    _formUrl.text = business?.publicFormUrl ?? '';
  }

  @override
  void dispose() {
    _slug.dispose();
    _formUrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsProvider>();
    context.select<SettingsProvider, Object?>((p) => (p.settings, p.loading));
    final business = settings.settings;
    final pal = context.pal;

    return PageScaffold(
      title: 'اتصال فرم رزرو',
      subtitle: 'فرم مستقل PHP روی هاست cPanel و متصل به همین Supabase',
      icon: Icons.link_rounded,
      showBackButton: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'فرم مشتری روی هاست cPanel نصب می‌شود و با همین شناسه به اطلاعات همین سالن در Supabase وصل می‌شود. '
                  'آدرس فرم را پس از نصب وارد کن تا از داخل اپ قابل مشاهده و اشتراک‌گذاری باشد.',
                  style: TextStyle(fontSize: 12, color: pal.textSecondary, height: 1.9),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _slug,
                  label: 'شناسه سالن (slug)',
                  icon: Icons.tag_rounded,
                  helper: '۳ تا ۶۴ کاراکتر؛ حروف لاتین، عدد و خط تیره',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: _formUrl,
                  label: 'آدرس عمومی فرم رزرو',
                  icon: Icons.language_rounded,
                  helper: 'آدرس HTTPS فرم نصب‌شده روی هاست؛ مثال: https://salon.example.com',
                  keyboardType: TextInputType.url,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                SolidButton(
                  label: 'ذخیره اتصال فرم',
                  icon: Icons.save_rounded,
                  height: 46,
                  onPressed: () async {
                    if (business == null) return;
                    final value = _slug.text.trim();
                    if (!RegExp(r'^[a-z0-9][a-z0-9-]{1,62}[a-z0-9]
                      AppToast.show(context, 'شناسه باید فقط شامل حروف لاتین، عدد و خط تیره باشد.', success: false);
                      return;
                    }
                    final formUrl = _formUrl.text.trim();
                    if (formUrl.isNotEmpty) {
                      final uri = Uri.tryParse(formUrl);
                      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
                        AppToast.show(context, 'آدرس فرم باید یک URL معتبر با HTTPS باشد.', success: false);
                        return;
                      }
                    }
                    await settings.saveBusiness(
                      business.copyWith(publicSlug: value.toLowerCase(), publicFormUrl: formUrl),
                      logTitle: 'به‌روزرسانی اتصال فرم رزرو',
                      logDescription: 'شناسه سالن و آدرس فرم cPanel ذخیره شد.',
                    );
                    if (context.mounted) AppToast.show(context, 'اتصال فرم ذخیره شد');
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
                    'فرم و اپلیکیشن از یک پروژه Supabase و یک شناسه سالن استفاده می‌کنند. تغییر خدمات، قیمت، ساعات کاری، تعطیلات، تم، موقعیت و گالری در همان داده‌های مشترک ذخیره می‌شود. '
                    'برای به‌روزرسانی لحظه‌ای فرم، Migration مربوط به Broadcast و نسخه جدید Edge Function باید روی پروژه فعال باشد.',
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
).hasMatch(value.toLowerCase())) {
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
