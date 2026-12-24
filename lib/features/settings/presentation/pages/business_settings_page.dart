import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../providers/business_settings_provider.dart';
import '../providers/settings_provider.dart';

/// Minimal business identity profile: name, logo, slogan, phone, address and Instagram.
class BusinessSettingsPage extends StatefulWidget {
  const BusinessSettingsPage({super.key});

  @override
  State<BusinessSettingsPage> createState() => _BusinessSettingsPageState();
}

class _BusinessSettingsPageState extends State<BusinessSettingsPage> {
  bool _validCardLuhn(String digits) {
    var sum = 0;
    var doubleDigit = false;
    for (var i = digits.length - 1; i >= 0; i--) {
      var digit = int.parse(digits[i]);
      if (doubleDigit) { digit *= 2; if (digit > 9) digit -= 9; }
      sum += digit;
      doubleDigit = !doubleDigit;
    }
    return sum % 10 == 0;
  }
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _slogan = TextEditingController();
  final _phone = TextEditingController();
  final _bankCardNumber = TextEditingController();
  final _bankCardHolder = TextEditingController();
  bool _paymentCardEnabled = false;
  final _instagram = TextEditingController();

  bool _saving = false;
  bool _uploadingLogo = false;
  bool _uploadingBankLogo = false;
  bool _savingTurnstile = false;
  bool _savingCallButton = false;
  String _logoUrl = '';
  Uint8List? _pendingLogoBytes;
  String _bankLogoUrl = '';
  Object? _lastPrefilledSettings;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.watch<BusinessSettingsProvider>();
    if (provider.loading || provider.settings == null ||
        identical(_lastPrefilledSettings, provider.settings)) return;
    _lastPrefilledSettings = provider.settings;
    final settings = provider.settings!;
    _name.text = settings.name;
    _slogan.text = settings.slogan;
    _phone.text = settings.phone;
    _bankCardNumber.text = settings.bankCardNumber;
    _bankCardHolder.text = settings.bankCardHolder;
    _paymentCardEnabled = settings.paymentCardEnabled;
    _instagram.text = settings.instagram;
    _logoUrl = settings.logoUrl;
    _bankLogoUrl = settings.bankLogoUrl;
  }

  @override
  void dispose() {
    _name.dispose();
    _slogan.dispose();
    _phone.dispose();
    _bankCardNumber.dispose();
    _bankCardHolder.dispose();
    _instagram.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
        maxWidth: 512,
        maxHeight: 512,
      );
      if (image == null || !mounted) return;
      final sourceBytes = await image.readAsBytes();
      if (sourceBytes.length > 15 * 1024 * 1024) {
        throw ArgumentError('حجم فایل ورودی لوگو بیش از حد مجاز است.');
      }
      final codec = await ui.instantiateImageCodec(
        sourceBytes,
        targetWidth: 512,
        targetHeight: 512,
      );
      final frame = await codec.getNextFrame();
      final pngData = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      codec.dispose();
      frame.image.dispose();
      if (pngData == null) throw ArgumentError('تبدیل تصویر لوگو به PNG ناموفق بود.');
      final bytes = pngData.buffer.asUint8List();
      if (bytes.length > 5 * 1024 * 1024) {
        throw ArgumentError('حجم لوگو باید حداکثر ۵ مگابایت باشد.');
      }
      setState(() => _pendingLogoBytes = bytes);
      AppToast.show(context, 'پیش‌نمایش لوگو آماده شد؛ برای ثبت تغییرات «ذخیره لوگو» را بزنید.');
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'انتخاب یا آماده‌سازی لوگو ناموفق بود');
    }
  }

  Future<void> _saveLogo() async {
    final bytes = _pendingLogoBytes;
    final provider = context.read<BusinessSettingsProvider>();
    final current = provider.settings;
    if (bytes == null || current == null) return;
    setState(() => _uploadingLogo = true);
    try {
      final previousLogoUrl = _logoUrl;
      final url = await provider.uploadLogo(bytes, 'png');
      await provider.saveBusiness(current.copyWith(logoUrl: url));
      await context.read<SettingsProvider>().load();
      if (previousLogoUrl.isNotEmpty && Uri.tryParse(previousLogoUrl)?.path != Uri.tryParse(url)?.path) {
        try {
          await provider.deleteLogo(previousLogoUrl);
        } catch (error) {
          debugPrint('[DateTime][BusinessLogo] Old logo cleanup failed: $error');
        }
      }
      if (!mounted) return;
      setState(() {
        _logoUrl = url;
        _pendingLogoBytes = null;
        _lastPrefilledSettings = provider.settings;
      });
      AppToast.show(context, 'لوگوی مجموعه ذخیره و در فرم رزرو به‌روزرسانی شد');
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'ذخیره لوگو ناموفق بود');
    } finally {
      if (mounted) setState(() => _uploadingLogo = false);
    }
  }

  Future<void> _deleteLogo() async {
    final provider = context.read<BusinessSettingsProvider>();
    final current = provider.settings;
    if (current == null || _logoUrl.isEmpty) return;
    setState(() => _uploadingLogo = true);
    try {
      final oldUrl = _logoUrl;
      await provider.saveBusiness(current.copyWith(logoUrl: ''));
      await context.read<SettingsProvider>().load();
      try {
        await provider.deleteLogo(oldUrl);
      } catch (error) {
        debugPrint('[DateTime][BusinessLogo] Logo object cleanup failed: $error');
      }
      if (!mounted) return;
      setState(() {
        _logoUrl = '';
        _pendingLogoBytes = null;
        _lastPrefilledSettings = provider.settings;
      });
      AppToast.show(context, 'لوگوی مجموعه حذف شد؛ فرم از تصویر پیش‌فرض استفاده می‌کند.');
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'حذف لوگو ناموفق بود');
    } finally {
      if (mounted) setState(() => _uploadingLogo = false);
    }
  }

  Future<void> _pickBankLogo() async {
    final provider = context.read<BusinessSettingsProvider>();
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 1000,
      );
      if (image == null || !mounted) return;
      setState(() => _uploadingBankLogo = true);
      final bytes = await image.readAsBytes();
      final mimeType = image.mimeType?.toLowerCase();
      final sourceExtension = image.name.contains('.')
          ? image.name.split('.').last.toLowerCase()
          : '';
      final extension = switch (mimeType) {
        'image/png' => 'png',
        'image/jpeg' || 'image/jpg' => 'jpg',
        'image/webp' => 'webp',
        _ => const {'png', 'jpg', 'jpeg', 'webp'}.contains(sourceExtension)
            ? sourceExtension
            : null,
      };
      if (extension == null) {
        throw ArgumentError('فرمت لوگوی بانک باید PNG، JPG یا WEBP باشد.');
      }
      final url = await provider.uploadBankLogo(bytes, extension);
      final current = provider.settings;
      if (current == null) throw StateError('اطلاعات مجموعه در دسترس نیست.');
      await provider.saveBusiness(current.copyWith(bankLogoUrl: url));
      await context.read<SettingsProvider>().load();
      if (!mounted) return;
      setState(() {
        _bankLogoUrl = url;
        _lastPrefilledSettings = provider.settings;
      });
      AppToast.show(context, 'لوگوی بانک با موفقیت بارگذاری شد');
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'بارگذاری لوگوی بانک ناموفق بود');
    } finally {
      if (mounted) setState(() => _uploadingBankLogo = false);
    }
  }

  Future<void> _updateTurnstile(bool enabled) async {
    setState(() => _savingTurnstile = true);
    try {
      await context.read<SettingsProvider>().updateCloudflareTurnstile(enabled);
      context.read<BusinessSettingsProvider>().syncCloudflareTurnstile(enabled);
      if (mounted) {
        AppToast.show(context, enabled
            ? 'تأیید ضدربات فعال شد.'
            : 'تأیید ضدربات غیرفعال شد.');
      }
    } catch (error) {
      if (mounted) {
        AppToast.showError(context, error, fallback: 'ذخیره تنظیم ضدربات ناموفق بود');
      }
    } finally {
      if (mounted) setState(() => _savingTurnstile = false);
    }
  }

  Future<void> _updateFloatingCallButton(bool enabled) async {
    setState(() => _savingCallButton = true);
    try {
      await context.read<SettingsProvider>().updateFloatingCallButton(enabled);
      if (mounted) AppToast.show(context, enabled
          ? 'دکمه تماس در فرم رزرو فعال شد.'
          : 'دکمه تماس در فرم رزرو غیرفعال شد.');
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'ذخیره وضعیت دکمه تماس ناموفق بود');
    } finally {
      if (mounted) setState(() => _savingCallButton = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final provider = context.read<BusinessSettingsProvider>();
    final current = provider.settings;
    if (current == null) {
      AppToast.show(context, provider.loadError ?? 'تنظیمات مجموعه بارگذاری نشده است.');
      return;
    }
    setState(() => _saving = true);
    try {
      await provider.saveBusiness(current.copyWith(
        name: _name.text.trim(),
        slogan: _slogan.text.trim(),
        phone: _phone.text.trim(),
        bankCardNumber: FaNum.toLatin(_bankCardNumber.text).replaceAll(RegExp(r'\D'), ''),
        bankCardHolder: _bankCardHolder.text.trim(),
        paymentCardEnabled: _paymentCardEnabled,
        instagram: _instagram.text.trim(),
        logoUrl: _logoUrl,
        logoText: _name.text.trim().isEmpty
            ? ''
            : _name.text.trim().substring(0, _name.text.trim().length > 2 ? 2 : 1),
      ));
      await context.read<SettingsProvider>().load();
      if (mounted) {
        _lastPrefilledSettings = provider.settings;
        AppToast.show(context, 'اطلاعات مجموعه ذخیره شد');
      }
    } catch (error) {
      if (mounted) AppToast.showError(context, error, fallback: 'ذخیره اطلاعات مجموعه ناموفق بود');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final provider = context.read<BusinessSettingsProvider>();
    context.select<BusinessSettingsProvider, Object?>((p) => (p.settings, p.loading));
    return PageScaffold(
      title: 'اطلاعات مجموعه',
      subtitle: 'مشخصات اصلی و راه‌های ارتباطی',
      icon: Icons.storefront_rounded,
      showBackButton: true,
      bottomContentPadding: 160,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (provider.loading && provider.settings == null)
              const LinearProgressIndicator(),
            if (provider.loadError != null)
              AppCard(child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('دریافت اطلاعات مجموعه از Supabase ناموفق بود. ${provider.loadError}',
                    style: TextStyle(color: pal.danger, height: 1.6)),
                  const SizedBox(height: 10),
                  SoftButton(label: 'تلاش دوباره', icon: Icons.refresh_rounded, onTap: provider.load),
                ],
              )),
            AppCard(child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SoftButton(
                            label: _uploadingLogo
                                ? 'در حال بارگذاری...'
                                : _pendingLogoBytes != null
                                    ? 'انتخاب لوگوی دیگر'
                                    : 'انتخاب لوگو',
                            icon: Icons.upload_rounded,
                            onTap: _uploadingLogo || provider.settings == null
                                ? null
                                : _pickLogo,
                          ),
                          if (_pendingLogoBytes != null) ...[
                            const SizedBox(height: 8),
                            SoftButton(
                              label: _uploadingLogo ? 'در حال ذخیره...' : 'ذخیره لوگو',
                              icon: Icons.save_rounded,
                              onTap: _uploadingLogo ? null : _saveLogo,
                            ),
                          ],
                          if (_logoUrl.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            SoftButton(
                              label: 'حذف لوگو',
                              icon: Icons.delete_outline_rounded,
                              onTap: _uploadingLogo ? null : _deleteLogo,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        color: pal.surfaceAlt,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: pal.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _pendingLogoBytes != null
                          ? Image.memory(_pendingLogoBytes!, fit: BoxFit.contain)
                          : _logoUrl.isEmpty
                              ? Icon(Icons.storefront_rounded, size: 42, color: pal.textMuted)
                              : Image.network(
                                  _logoUrl,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => Icon(
                                    Icons.broken_image_outlined,
                                    size: 40,
                                    color: pal.textMuted,
                                  ),
                                ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'PNG، JPG یا WEBP · حداکثر ۵ مگابایت · تصویر به ۵۱۲ پیکسل بهینه می‌شود',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, color: pal.textMuted),
                ),
                const SizedBox(height: 18),
                AppTextField(
                  controller: _name,
                  label: 'نام مجموعه',
                  icon: Icons.storefront_outlined,
                  validator: (v) => Validators.required(v, label: 'نام مجموعه'),
                ),
                const SizedBox(height: 12),
                AppTextField(controller: _slogan, label: 'شعار', icon: Icons.campaign_outlined),
              ],
            )),
            const SizedBox(height: 12),
            AppCard(child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(title: 'اطلاعات تماس'),
                const SizedBox(height: 12),
                AppTextField(
                  controller: _phone,
                  label: 'شماره تلفن',
                  icon: Icons.call_outlined,
                  numericFa: true,
                  validator: (v) => Validators.required(v, label: 'شماره تلفن'),
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: _bankCardNumber,
                  label: 'شماره کارت بانکی',
                  icon: Icons.credit_card_rounded,
                  numericFa: true,
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final digits = FaNum.toLatin(v ?? '').replaceAll(RegExp(r'\D'), '');
                    if (digits.isEmpty) return null;
                    if (digits.length != 16) return 'شماره کارت باید ۱۶ رقم باشد';
                    if (!_validCardLuhn(digits)) return 'شماره کارت معتبر نیست';
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                AppTextField(controller: _bankCardHolder, label: 'نام صاحب کارت', icon: Icons.person_outline_rounded),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('نمایش اطلاعات پرداخت در فرم رزرو'),
                  subtitle: const Text('با خاموش کردن، اطلاعات کارت از فرم عمومی مخفی می‌شود.'),
                  value: _paymentCardEnabled,
                  onChanged: (value) => setState(() => _paymentCardEnabled = value),
                ),
                Row(
                  children: [
                    Container(
                      width: 58,
                      height: 48,
                      decoration: BoxDecoration(
                        color: pal.surfaceAlt,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: pal.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _bankLogoUrl.isEmpty
                          ? Icon(Icons.account_balance_rounded, color: pal.textMuted)
                          : Image.network(
                              _bankLogoUrl,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Icon(Icons.account_balance_rounded, color: pal.textMuted),
                            ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('لوگوی بانک', style: TextStyle(color: pal.textPrimary, fontSize: 12, fontWeight: FontWeight.w700)),
                          Text('این تصویر در فرم رزرو کنار اطلاعات کارت نمایش داده می‌شود.',
                            style: TextStyle(color: pal.textMuted, fontSize: 10, height: 1.5)),
                        ],
                      ),
                    ),
                    SoftButton(
                      label: _uploadingBankLogo ? 'در حال بارگذاری...' : 'آپلود لوگو',
                      icon: Icons.upload_rounded,
                      onTap: _uploadingBankLogo || provider.settings == null ? null : _pickBankLogo,
                    ),
                  ],
                ),

              ],
            )),
            const SizedBox(height: 12),
            AppCard(child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(title: 'شبکه اجتماعی'),
                const SizedBox(height: 12),
                AppTextField(controller: _instagram, label: 'اینستاگرام', icon: Icons.camera_alt_outlined),
              ],
            )),
            const SizedBox(height: 12),
            AppCard(child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(title: 'امنیت فرم رزرو'),
                const SizedBox(height: 6),
                Text(
                  'برای جلوگیری از ثبت رزروهای خودکار و رباتی، تأیید Cloudflare را روشن یا خاموش کنید.',
                  style: TextStyle(fontSize: 11, height: 1.6, color: pal.textMuted),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Icons.shield_outlined, color: pal.primaryBright),
                  title: const Text('تأیید ضدربات Cloudflare'),
                  subtitle: const Text('اعمال روی فرم رزرو عمومی'),
                  value: context.watch<SettingsProvider>().settings?.cloudflareTurnstileEnabled ?? true,
                  onChanged: _savingTurnstile ? null : _updateTurnstile,
                ),
                const Divider(height: 8),
                Row(
                  children: [
                    Icon(Icons.call_rounded, color: pal.primaryBright),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'دکمه تماس شناور',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (context.watch<SettingsProvider>().settings?.floatingCallButtonEnabled ?? true)
                      Text('نمایش فعال', style: TextStyle(color: pal.success, fontSize: 11, fontWeight: FontWeight.w700))
                    else
                      Text('مخفی', style: TextStyle(color: pal.textMuted, fontSize: 11, fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SoftButton(
                        label: _savingCallButton ? 'در حال ذخیره...' : 'نمایش دکمه',
                        icon: Icons.visibility_rounded,
                        onTap: _savingCallButton ||
                                (context.read<SettingsProvider>().settings?.floatingCallButtonEnabled ?? true)
                            ? null
                            : () => _updateFloatingCallButton(true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SoftButton(
                        label: 'لغو نمایش',
                        icon: Icons.visibility_off_rounded,
                        onTap: _savingCallButton ||
                                !(context.read<SettingsProvider>().settings?.floatingCallButtonEnabled ?? true)
                            ? null
                            : () => _updateFloatingCallButton(false),
                      ),
                    ),
                  ],
                ),
              ],
            )),
            const SizedBox(height: 14),
            SolidButton(
              label: 'ذخیره تغییرات',
              icon: Icons.save_rounded,
              loading: _saving,
              onPressed: _saving || _uploadingLogo || _uploadingBankLogo || provider.settings == null ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
