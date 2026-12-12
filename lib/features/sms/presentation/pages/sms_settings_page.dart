import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/models/business_settings.dart';
import '../providers/sms_provider.dart';

/// تنظیمات امن پنل پیامک.
class SmsSettingsPage extends StatefulWidget {
  const SmsSettingsPage({super.key});

  @override
  State<SmsSettingsPage> createState() => _SmsSettingsPageState();
}

class _SmsSettingsPageState extends State<SmsSettingsPage> {
  final _formKey = GlobalKey<FormState>();
  final _apiKey = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _sender = TextEditingController();
  final _endpoint = TextEditingController();
  final _testPhone = TextEditingController(text: '09121234567');

  String _providerName = 'کاوه‌نگار';
  bool _enabled = false;
  bool _patternMode = true;
  bool _maskKey = true;
  bool _maskPassword = true;
  bool _hasSavedApiKey = false;
  bool _prefilled = false;
  int _credit = 0;
  SmsConnectionStatus _status = SmsConnectionStatus.notConfigured;

  static const _providers = ['کاوه‌نگار', 'ملی‌پیامک'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    final settings = context.read<SmsProvider>().provider;
    _providerName = settings.providerName;
    _apiKey.text = settings.apiKey;
    _hasSavedApiKey = settings.hasApiKey;
    _username.text = settings.username;
    _password.text = settings.password;
    _sender.text = settings.senderNumber;
    _endpoint.text = settings.endpoint;
    _enabled = settings.isEnabled;
    _patternMode = settings.patternMode;
    _credit = settings.credit;
    _status = settings.status;
  }

  @override
  void dispose() {
    _apiKey.dispose();
    _username.dispose();
    _password.dispose();
    _sender.dispose();
    _endpoint.dispose();
    _testPhone.dispose();
    super.dispose();
  }

  SmsProviderSettings get _current => SmsProviderSettings(
        providerName: _providerName,
        apiKey: _apiKey.text.trim(),
        username: _username.text.trim(),
        password: _password.text.trim(),
        senderNumber: _sender.text.trim(),
        endpoint: _providerName.contains('ملی') ? 'https://rest.payamak-panel.com' : 'https://api.kavenegar.com/v1',
        isEnabled: _enabled,
        status: _status,
        credit: _credit,
        patternMode: _patternMode,
        hasApiKey: _hasSavedApiKey || _apiKey.text.trim().isNotEmpty,
      );

  bool get _isMelipayamak => _providerName.contains('ملی');

  @override
  Widget build(BuildContext context) {
    final provider = context.read<SmsProvider>();
    context.select<SmsProvider, Object?>((p) => (p.provider, p.stats, p.templates, p.loading, p.loadingBodies, p.testing, p.sendingTest, p.error));
    final pal = context.pal;
    final statusColor = switch (_status) {
      SmsConnectionStatus.connected => pal.success,
      SmsConnectionStatus.failed => pal.danger,
      SmsConnectionStatus.testing => pal.warning,
      SmsConnectionStatus.notConfigured => pal.textMuted,
    };

    return PageScaffold(
      title: 'تنظیمات پنل پیامک',
      subtitle: 'پیکربندی ارائه‌دهنده و اعتبارسنجی اتصال',
      icon: Icons.settings_suggest_rounded,
      showBackButton: true,
      bottomContentPadding: 104,
      actions: [
        SoftButton(label: 'قالب پیامک‌ها', icon: Icons.article_outlined, onTap: () => context.push('/sms/templates')),
      ],
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              gradient: LinearGradient(
                colors: [statusColor.withValues(alpha: 0.2), pal.surface],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderColor: statusColor.withValues(alpha: 0.4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconTile(icon: Icons.sms_rounded, color: statusColor, size: 40, radius: 12),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              provider.provider.providerName,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: pal.textPrimary),
                            ),
                            Text(
                              'اعتبار باقیمانده: ${FaNum.ofInt(provider.provider.credit)} پیامک',
                              style: TextStyle(fontSize: 10.5, color: pal.textMuted),
                            ),
                          ],
                        ),
                      ),
                      StatusBadge(label: _status.label, color: statusColor, dense: true),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AppSwitchRow(
                    title: 'سرویس پیامک فعال باشد',
                    description: 'ارسال خودکار پیامک تأیید و یادآوری پس از فعال‌سازی انجام می‌شود.',
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                    icon: Icons.power_settings_new_rounded,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(title: 'اطلاعات ارائه‌دهنده'),
                  const SizedBox(height: 14),
                  AppDropdown<String>(
                    label: 'ارائه‌دهنده پیامک',
                    items: _providers,
                    value: _providerName,
                    onChanged: (v) => setState(() {
                      final nextProvider = v ?? _providerName;
                      if (nextProvider != _providerName) {
                        _hasSavedApiKey = false;
                        _apiKey.clear();
                      }
                      _providerName = nextProvider;
                      _endpoint.text = _providerName.contains('ملی')
                          ? 'https://rest.payamak-panel.com'
                          : 'https://api.kavenegar.com/v1';
                    }),
                  ),
                  if (_isMelipayamak) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: pal.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: pal.primary.withValues(alpha: 0.25)),
                      ),
                      child: Text(
                        'ملی‌پیامک: نام کاربری پنل + API Key الزامی است. در این حالت API Key به‌عنوان رمز وب‌سرویس ارسال می‌شود و شماره فرستنده لازم نیست. برای ارسال خدماتی، «حالت پترن» را فعال کنید و در صفحه قالب‌ها، الگوی هر پیامک (BodyID) را انتخاب کنید.',
                        style: TextStyle(fontSize: 10.5, color: pal.textSecondary, height: 1.8),
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppSwitchRow(
                      title: 'حالت پترن (الگو)',
                      description: 'ارسال خدماتی بر اساس الگوی تأییدشده؛ برای ملی‌پیامک پیشنهادی است.',
                      value: _patternMode,
                      onChanged: (v) => setState(() => _patternMode = v),
                      icon: Icons.rule_folder_outlined,
                    ),
                  ],
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _apiKey,
                    label: 'کلید API',
                    hint: _hasSavedApiKey ? 'کلید ذخیره شده است؛ برای تعویض، کلید جدید وارد کنید' : 'کلید API پنل ملی پیامک',
                    icon: Icons.vpn_key_outlined,
                    obscure: _maskKey,
                    validator: (v) => (v == null || v.trim().isEmpty) && _hasSavedApiKey
                        ? null
                        : Validators.required(v, label: 'کلید API'),
                    suffix: IconButton(
                      icon: Icon(_maskKey ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                          size: 17, color: pal.textMuted),
                      onPressed: () => setState(() => _maskKey = !_maskKey),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          controller: _username,
                          label: 'نام کاربری پنل',
                          icon: Icons.person_outline_rounded,
                          validator: (v) => _isMelipayamak
                              ? Validators.required(v, label: 'نام کاربری')
                              : Validators.username(v),
                        ),
                      ),
                      if (!_isMelipayamak) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: AppTextField(
                            controller: _password,
                            label: 'رمز عبور',
                            icon: Icons.lock_outline_rounded,
                            obscure: _maskPassword,
                            suffix: IconButton(
                              icon: Icon(_maskPassword ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                                  size: 17, color: pal.textMuted),
                              onPressed: () => setState(() => _maskPassword = !_maskPassword),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!_isMelipayamak) ...[
                    Row(
                      children: [
                        Expanded(
                          child: AppTextField(
                            controller: _sender,
                            label: 'شماره فرستنده',
                            hint: '10004341',
                            icon: Icons.numbers_rounded,
                            numericFa: true,
                            validator: (v) => Validators.required(v, label: 'شماره فرستنده'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SolidButton(
                        label: 'ذخیره تنظیمات',
                        icon: Icons.save_rounded,
                        height: 46,
                        onPressed: () async {
                          if (!_formKey.currentState!.validate()) return;
                          await provider.saveProvider(_current);
                          if (context.mounted) AppToast.show(context, 'تنظیمات پیامک ذخیره شد');
                        },
                      ),
                      SoftButton(
                        label: 'مدیریت الگوها',
                        icon: Icons.rule_folder_outlined,
                        onTap: () => context.push('/sms/templates'),
                      ),
                      SolidButton(
                        label: provider.testing ? 'در حال بررسی...' : 'تست اتصال',
                        icon: Icons.wifi_tethering_rounded,
                        height: 46,
                        outlined: true,
                        loading: provider.testing,
                        onPressed: () async {
                          setState(() => _status = SmsConnectionStatus.testing);
                          final result = await provider.testConnection(_current);
                          if (!context.mounted) return;
                          setState(() => _status = result);
                          AppToast.show(
                            context,
                            result == SmsConnectionStatus.connected
                                ? 'اتصال واقعی با پنل پیامک برقرار شد'
                                : 'اتصال ناموفق بود؛ نام کاربری، کلید API و نشانی سرویس را بررسی کنید',
                            success: result == SmsConnectionStatus.connected,
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'اطلاعات دسترسی فقط در فضای امن سرور نگهداری می‌شوند و نشانی سرویس‌دهنده از فهرست مجاز انتخاب می‌شود.',
                    style: TextStyle(fontSize: 10, color: pal.textMuted, height: 1.7),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(title: 'ارسال پیامک آزمایشی'),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          controller: _testPhone,
                          label: 'شماره گیرنده',
                          icon: Icons.call_outlined,
                          keyboardType: TextInputType.phone,
                          numericFa: true,
                        ),
                      ),
                      const SizedBox(width: 10),
                      SolidButton(
                        label: 'ارسال تست',
                        icon: Icons.send_rounded,
                        height: 48,
                        loading: provider.sendingTest,
                        onPressed: () async {
                          final message = await provider.sendTest(
                            phone: _testPhone.text.trim(),
                            recipient: 'کاربر آزمایشی',
                          );
                          if (context.mounted) {
                            AppToast.show(context, 'پیامک آزمایشی ثبت شد (${message.status.label})');
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
