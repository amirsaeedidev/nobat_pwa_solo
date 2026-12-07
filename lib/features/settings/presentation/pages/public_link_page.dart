import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../providers/settings_provider.dart';

/// Public Cloudflare booking profile and payment details.
class PublicLinkPage extends StatefulWidget {
  const PublicLinkPage({super.key});

  @override
  State<PublicLinkPage> createState() => _PublicLinkPageState();
}

class _PublicLinkPageState extends State<PublicLinkPage> {
  final _slug = TextEditingController();
  final _gallery = TextEditingController();
  final _bankName = TextEditingController();
  final _accountHolder = TextEditingController();
  final _cardNumber = TextEditingController();
  final _sheba = TextEditingController();
  final _paymentInstructions = TextEditingController();
  bool _paymentEnabled = false;
  bool _prefilled = false;

  Future<void> _pickGalleryImage() async {
    final current = _gallery.text
        .split(RegExp(r'\r?\n'))
        .where((value) => value.trim().isNotEmpty)
        .length;
    if (current >= 12) {
      AppToast.show(context, 'حداکثر ۱۲ تصویر برای گالری مجاز است.', success: false);
      return;
    }
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1800,
      imageQuality: 84,
    );
    if (picked == null || !mounted) return;
    try {
      final name = picked.name.trim();
      final dot = name.lastIndexOf('.');
      final extension = dot > 0 ? name.substring(dot + 1).toLowerCase() : 'jpg';
      final url = await context.read<SettingsProvider>().uploadGalleryImage(
            await picked.readAsBytes(),
            extension,
          );
      if (!mounted) return;
      final lines = _gallery.text.trim().isEmpty ? <String>[] : _gallery.text.trim().split(RegExp(r'\r?\n'));
      lines.add(url);
      setState(() => _gallery.text = lines.join('\n'));
      AppToast.show(context, 'تصویر در Supabase Storage بارگذاری شد.');
    } catch (error) {
      if (mounted) AppToast.show(context, 'بارگذاری تصویر ناموفق بود: $error', success: false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    final business = context.read<SettingsProvider>().settings;
    if (business == null) return;
    _prefilled = true;
    _slug.text = business.publicSlug;
    _gallery.text = business.galleryUrls.join('\n');
    _paymentEnabled = business.paymentEnabled;
    _bankName.text = business.bankName;
    _accountHolder.text = business.accountHolder;
    _cardNumber.text = business.cardNumber;
    _sheba.text = business.sheba;
    _paymentInstructions.text = business.paymentInstructions;
  }

  @override
  void dispose() {
    _slug.dispose();
    _gallery.dispose();
    _bankName.dispose();
    _accountHolder.dispose();
    _cardNumber.dispose();
    _sheba.dispose();
    _paymentInstructions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsProvider>();
    context.select<SettingsProvider, Object?>((p) => (p.settings, p.loading, p.saving));
    final business = settings.settings;
    final pal = context.pal;

    return PageScaffold(
      title: 'اتصال فرم Cloudflare',
      subtitle: 'مدیریت اطلاعاتی که در فرم رزرو عمومی نمایش داده می‌شود',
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
                  'شناسه اتصال سالن',
                  style: TextStyle(fontWeight: FontWeight.w700, color: pal.textPrimary),
                ),
                const SizedBox(height: 8),
                AppTextField(
                  controller: _slug,
                  label: 'شناسه سالن (slug)',
                  icon: Icons.tag_rounded,
                  helper: 'فقط حروف لاتین، عدد و خط تیره',
                ),
                const SizedBox(height: 10),
                Text(
                  'فرم روی Cloudflare Pages میزبانی می‌شود. آدرس pages.dev یا دامنه اختصاصی را هنگام تنظیم Cloudflare تعیین می‌کنی.',
                  style: TextStyle(fontSize: 11, color: pal.textMuted, height: 1.8),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'گالری تصاویر فرم رزرو',
                  style: TextStyle(fontWeight: FontWeight.w700, color: pal.textPrimary),
                ),
                const SizedBox(height: 8),
                AppTextField(
                  controller: _gallery,
                  label: 'آدرس تصاویر (هر آدرس در یک خط)',
                  icon: Icons.photo_library_outlined,
                  helper: 'می‌توانی تصویر را از دستگاه انتخاب کنی یا آدرس HTTPS وارد کنی؛ حداکثر ۱۲ تصویر',
                  maxLines: 5,
                ),
                const SizedBox(height: 10),
                SolidButton(
                  label: 'بارگذاری تصویر در Supabase',
                  icon: Icons.cloud_upload_outlined,
                  outlined: true,
                  height: 44,
                  onPressed: _pickGalleryImage,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _paymentEnabled,
                  onChanged: (value) => setState(() => _paymentEnabled = value),
                  title: const Text('نمایش اطلاعات پرداخت'),
                  subtitle: const Text('برای دریافت بیعانه در فرم رزرو'),
                ),
                if (_paymentEnabled) ...[
                  const SizedBox(height: 8),
                  AppTextField(
                    controller: _bankName,
                    label: 'نام بانک',
                    icon: Icons.account_balance_outlined,
                  ),
                  const SizedBox(height: 8),
                  AppTextField(
                    controller: _accountHolder,
                    label: 'نام صاحب حساب',
                    icon: Icons.person_outline_rounded,
                  ),
                  const SizedBox(height: 8),
                  AppTextField(
                    controller: _cardNumber,
                    label: 'شماره کارت',
                    icon: Icons.credit_card_rounded,
                  ),
                  const SizedBox(height: 8),
                  AppTextField(
                    controller: _sheba,
                    label: 'شماره شبا',
                    icon: Icons.account_balance_wallet_outlined,
                  ),
                  const SizedBox(height: 8),
                  AppTextField(
                    controller: _paymentInstructions,
                    label: 'توضیحات پرداخت',
                    icon: Icons.notes_rounded,
                    maxLines: 3,
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'اطلاعات بانکی در صورت فعال بودن، برای مشتریان فرم رزرو قابل مشاهده خواهد بود؛ اطلاعات محرمانه یا رمز کارت را اینجا وارد نکن.',
                  style: TextStyle(fontSize: 11, color: pal.textMuted, height: 1.8),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SolidButton(
            label: settings.saving ? 'در حال ذخیره...' : 'ذخیره تنظیمات فرم رزرو',
            icon: Icons.save_rounded,
            height: 46,
            onPressed: settings.saving || business == null
                ? null
                : () async {
                    final slug = _slug.text.trim().toLowerCase();
                    if (!RegExp(r'^[a-z0-9][a-z0-9-]{1,62}[a-z0-9]$').hasMatch(slug)) {
                      AppToast.show(context, 'شناسه سالن معتبر نیست؛ حداقل ۳ کاراکتر و فقط حروف لاتین، عدد و خط تیره.', success: false);
                      return;
                    }
                    final gallery = _gallery.text
                        .split(RegExp(r'\r?\n'))
                        .map((value) => value.trim())
                        .where((value) => value.isNotEmpty)
                        .toList(growable: false);
                    if (gallery.length > 12 || gallery.any((value) {
                      final uri = Uri.tryParse(value);
                      return uri == null || uri.scheme != 'https' || uri.host.isEmpty;
                    })) {
                      AppToast.show(context, 'گالری باید حداکثر ۱۲ آدرس معتبر HTTPS داشته باشد.', success: false);
                      return;
                    }
                    final normalizedCard = FaNum.toLatin(_cardNumber.text).replaceAll(RegExp(r'\D'), '');
                    final normalizedSheba = FaNum.toLatin(_sheba.text).replaceAll(RegExp(r'\s'), '').toUpperCase();
                    final validCard = normalizedCard.length == 16;
                    final validSheba = RegExp(r'^IR\d{24}                      AppToast.show(context, 'برای فعال‌سازی پرداخت، نام صاحب حساب و شماره کارت ۱۶ رقمی یا شبای معتبر وارد کن.', success: false);
                      return;
                    }
                    try {
                      await settings.saveBusiness(
                        business.copyWith(
                          publicSlug: slug,
                          galleryUrls: gallery,
                          paymentEnabled: _paymentEnabled,
                          bankName: _bankName.text.trim(),
                          accountHolder: _accountHolder.text.trim(),
                          cardNumber: FaNum.toLatin(_cardNumber.text).replaceAll(RegExp(r'\s'), ''),
                          sheba: FaNum.toLatin(_sheba.text).replaceAll(RegExp(r'\s'), '').toUpperCase(),
                          paymentInstructions: _paymentInstructions.text.trim(),
                        ),
                        logTitle: 'به‌روزرسانی فرم رزرو Cloudflare',
                        logDescription: 'شناسه عمومی، گالری و اطلاعات پرداخت فرم رزرو به‌روزرسانی شد.',
                      );
                      if (context.mounted) AppToast.show(context, 'تنظیمات فرم رزرو ذخیره شد');
                    } catch (error) {
                      if (context.mounted) AppToast.show(context, 'ذخیره تنظیمات ناموفق بود: $error', success: false);
                    }
                  },
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_outlined, color: pal.primaryBright, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'ثبت رزرو و رسید از طریق Edge Function انجام می‌شود. کلید service_role در Flutter و Cloudflare قرار نمی‌گیرد. اطلاعات پرداخت بالا عمومی است و فقط برای نمایش به مشتری استفاده می‌شود.',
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
).hasMatch(normalizedSheba);
                    if (_paymentEnabled &&
                        (_accountHolder.text.trim().isEmpty || (!validCard && !validSheba))) {
                      AppToast.show(context, 'برای فعال‌سازی پرداخت، نام صاحب حساب و شماره کارت ۱۶ رقمی یا شبای معتبر وارد کن.', success: false);
                      return;
                    }
                    try {
                      await settings.saveBusiness(
                        business.copyWith(
                          publicSlug: slug,
                          galleryUrls: gallery,
                          paymentEnabled: _paymentEnabled,
                          bankName: _bankName.text.trim(),
                          accountHolder: _accountHolder.text.trim(),
                          cardNumber: _cardNumber.text.replaceAll(RegExp(r'\s'), ''),
                          sheba: _sheba.text.replaceAll(RegExp(r'\s'), '').toUpperCase(),
                          paymentInstructions: _paymentInstructions.text.trim(),
                        ),
                        logTitle: 'به‌روزرسانی فرم رزرو Cloudflare',
                        logDescription: 'شناسه عمومی، گالری و اطلاعات پرداخت فرم رزرو به‌روزرسانی شد.',
                      );
                      if (context.mounted) AppToast.show(context, 'تنظیمات فرم رزرو ذخیره شد');
                    } catch (error) {
                      if (context.mounted) AppToast.show(context, 'ذخیره تنظیمات ناموفق بود: $error', success: false);
                    }
                  },
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_outlined, color: pal.primaryBright, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'ثبت رزرو و رسید از طریق Edge Function انجام می‌شود. کلید service_role در Flutter و Cloudflare قرار نمی‌گیرد. اطلاعات پرداخت بالا عمومی است و فقط برای نمایش به مشتری استفاده می‌شود.',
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
