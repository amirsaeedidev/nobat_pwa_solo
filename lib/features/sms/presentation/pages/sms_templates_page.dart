import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/models/sms_message.dart';
import '../providers/sms_provider.dart';

/// مدیریت مجزای قالب‌های پیامک مشتری و مدیر مجموعه.
class SmsTemplatesPage extends StatefulWidget {
  const SmsTemplatesPage({super.key});

  @override
  State<SmsTemplatesPage> createState() => _SmsTemplatesPageState();
}

class _SmsTemplatesPageState extends State<SmsTemplatesPage> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SmsProvider>();
    final pal = context.pal;

    return PageScaffold(
      title: 'قالب‌های پیامک',
      subtitle: 'مدیریت پیامک‌های مشتری و مدیر مجموعه',
      icon: Icons.article_rounded,
      showBackButton: true,
      bottomContentPadding: 104,
      actions: [
        SoftButton(label: 'تنظیمات پیامک', icon: Icons.settings_rounded, onTap: () => context.push('/sms/settings')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTabs(pal),
          const SizedBox(height: 14),
          if (_selectedTab == 0) ..._customerContent(context, provider, pal)
          else ..._adminContent(context, provider, pal),
        ],
      ),
    );
  }

  Widget _buildTabs(AppPalette pal) {
    Widget tab(String label, int index, IconData icon) {
      final selected = _selectedTab == index;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () => setState(() => _selectedTab = index),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 17, color: selected ? pal.primaryBright : pal.textMuted),
                    const SizedBox(width: 7),
                    Text(label, style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? pal.textPrimary : pal.textMuted,
                    )),
                  ],
                ),
                const SizedBox(height: 10),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 3,
                  width: selected ? 72 : 26,
                  decoration: BoxDecoration(
                    color: selected ? pal.primary : pal.border,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: pal.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: pal.border),
      ),
      child: Row(children: [
        tab('پیامک مشتری', 0, Icons.person_outline_rounded),
        Container(width: 1, height: 34, color: pal.border),
        tab('پیامک ادمین', 1, Icons.admin_panel_settings_outlined),
      ]),
    );
  }

  List<Widget> _customerContent(BuildContext context, SmsProvider provider, AppPalette pal) {
    final templates = provider.templates.where((item) => !item.key.startsWith('admin_')).toList();
    return [
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(title: 'یادآوری خودکار مشتری', subtitle: 'زمان ارسال یادآوری پیش از نوبت'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final hours in const [24, 12, 2])
                  GestureDetector(
                    onTap: () async {
                      final current = [...provider.dbSettingsNotifications.reminderHours];
                      final updated = current.contains(hours)
                          ? current.where((h) => h != hours).toList()
                          : ([...current, hours]..sort((a, b) => b.compareTo(a)));
                      await provider.saveNotifications(
                        provider.dbSettingsNotifications.copyWith(reminderHours: updated),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: provider.dbSettingsNotifications.reminderHours.contains(hours)
                            ? pal.primary.withValues(alpha: 0.18)
                            : pal.surfaceAlt,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: provider.dbSettingsNotifications.reminderHours.contains(hours)
                              ? pal.primary
                              : pal.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.alarm_rounded, size: 13, color: pal.primaryBright),
                          const SizedBox(width: 5),
                          Text(
                            '${FaNum.ofInt(hours)} ساعت قبل',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: pal.textPrimary),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'زمان‌های پیش‌فرض پیامک مشتری را می‌توانید جداگانه فعال یا غیرفعال کنید.',
              style: TextStyle(fontSize: 10.5, color: pal.textMuted),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      ..._templateCards(context, templates, provider, pal),
      _placeholdersCard(pal, admin: false),
      const SizedBox(height: 12),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(title: 'تنظیمات پیامک مشتری'),
            const SizedBox(height: 8),
            const _NotificationToggles(),
          ],
        ),
      ),
    ];
  }

  List<Widget> _adminContent(BuildContext context, SmsProvider provider, AppPalette pal) {
    final templates = provider.templates.where((item) => item.key.startsWith('admin_')).toList();
    final settings = provider.dbSettingsNotifications;
    return [
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(title: 'شماره دریافت پیامک ادمین'),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: pal.primaryBright),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'پیامک‌های این بخش به شماره موبایل ثبت‌شده در «اطلاعات مجموعه» ارسال می‌شوند. برای دریافت پیامک، شماره موبایل ادمین را آنجا تکمیل کنید.',
                    style: TextStyle(fontSize: 11, color: pal.textSecondary, height: 1.8),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(title: 'زمان‌بندی دلخواه یادآوری ادمین', subtitle: 'زمان را بر حسب ساعت مانده به نوبت اضافه یا حذف کنید'),
            const SizedBox(height: 12),
            if (settings.adminReminderHours.isEmpty)
              Text('هنوز زمانی اضافه نشده است.', style: TextStyle(fontSize: 11, color: pal.textMuted)),
            if (settings.adminReminderHours.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final hours in settings.adminReminderHours)
                    Container(
                      padding: const EdgeInsetsDirectional.only(start: 12, end: 4, top: 4, bottom: 4),
                      decoration: BoxDecoration(
                        color: pal.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(color: pal.primary.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.alarm_rounded, size: 14, color: pal.primaryBright),
                          const SizedBox(width: 6),
                          Text('${FaNum.ofInt(hours)} ساعت قبل',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: pal.textPrimary)),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                            padding: EdgeInsets.zero,
                            icon: Icon(Icons.close_rounded, size: 15, color: pal.danger),
                            tooltip: 'حذف زمان',
                            onPressed: () async {
                              final updated = settings.adminReminderHours.where((item) => item != hours).toList();
                              await provider.saveNotifications(settings.copyWith(adminReminderHours: updated));
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            SoftButton(
              label: 'افزودن زمان دلخواه',
              icon: Icons.add_alarm_rounded,
              expanded: true,
              onTap: () => _addAdminReminderTime(context, provider),
            ),
            const SizedBox(height: 8),
            Text('بازه مجاز از ۱ تا ۷۲۰ ساعت است. هر زمان فقط یک‌بار برای هر نوبت ارسال می‌شود.',
              style: TextStyle(fontSize: 10.5, color: pal.textMuted)),
          ],
        ),
      ),
      const SizedBox(height: 12),
      ..._templateCards(context, templates, provider, pal),
      _placeholdersCard(pal, admin: true),
    ];
  }

  List<Widget> _templateCards(
    BuildContext context,
    List<SmsTemplate> templates,
    SmsProvider provider,
    AppPalette pal,
  ) {
    if (templates.isEmpty) {
      return [
        AppCard(child: Text('قالبی برای نمایش وجود ندارد.', style: TextStyle(fontSize: 11, color: pal.textMuted))),
        const SizedBox(height: 10),
      ];
    }
    return [
      for (final template in templates) ...[
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconTile(
                    icon: template.isEnabled ? Icons.mark_email_read_rounded : Icons.pause_circle_outline_rounded,
                    color: template.isEnabled ? pal.primary : pal.textMuted,
                    size: 34,
                    radius: 11,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(template.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: pal.textPrimary)),
                        Text(
                          '${template.isEnabled ? 'فعال' : 'غیرفعال'}${template.hasPattern ? ' • BodyID: ${FaNum.convert(template.patternCode!)}' : ' • BodyID ثبت نشده'}',
                          style: TextStyle(fontSize: 10, color: template.isEnabled ? pal.success : pal.textMuted),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: template.isEnabled,
                    activeTrackColor: pal.primary,
                    activeThumbColor: Colors.white,
                    onChanged: (v) => provider.saveTemplate(template.copyWith(isEnabled: v)),
                  ),
                  SoftButton(
                    label: 'ویرایش',
                    icon: Icons.edit_rounded,
                    dense: true,
                    onTap: () => _editTemplate(context, template),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: pal.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: pal.border),
                ),
                child: Text(template.body, style: TextStyle(fontSize: 11, color: pal.textSecondary, height: 1.9)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    ];
  }

  Widget _placeholdersCard(AppPalette pal, {required bool admin}) {
    final placeholders = admin ? SmsTemplate.adminPlaceholders : SmsTemplate.placeholders;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(title: 'متغیرهای قابل استفاده'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final placeholder in placeholders) StatusBadge(label: placeholder, color: pal.purple, dense: true)],
          ),
        ],
      ),
    );
  }

  Future<void> _addAdminReminderTime(BuildContext context, SmsProvider provider) async {
    final controller = TextEditingController();
    final result = await showAppSheet<int>(
      context,
      title: 'افزودن زمان یادآوری ادمین',
      bottomOffset: 104,
      child: Builder(
        builder: (sheetContext) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              controller: controller,
              label: 'چند ساعت قبل از نوبت؟',
              hint: 'مثلاً ۳۶',
              keyboardType: TextInputType.number,
              helper: 'عدد بین ۱ تا ۷۲۰ وارد کنید.',
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: SoftButton(label: 'انصراف', expanded: true,
                  onTap: () => Navigator.of(sheetContext).pop())),
                const SizedBox(width: 10),
                Expanded(child: SolidButton(label: 'افزودن', icon: Icons.add_rounded, height: 44,
                  onPressed: () {
                    final value = int.tryParse(FaNum.toLatin(controller.text.trim()));
                    if (value == null || value < 1 || value > 720) {
                      AppToast.show(sheetContext, 'عدد باید بین ۱ تا ۷۲۰ ساعت باشد');
                      return;
                    }
                    Navigator.of(sheetContext).pop(value);
                  })),
              ],
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result == null || !context.mounted) return;
    final current = provider.dbSettingsNotifications;
    if (current.adminReminderHours.contains(result)) {
      AppToast.show(context, 'این زمان قبلاً اضافه شده است');
      return;
    }
    final updated = [...current.adminReminderHours, result]..sort();
    await provider.saveNotifications(current.copyWith(adminReminderHours: updated));
    if (context.mounted) AppToast.show(context, 'زمان یادآوری ادمین ذخیره شد');
  }

  Future<void> _editTemplate(BuildContext context, SmsTemplate template) async {
    final bodyController = TextEditingController(text: template.body);
    final bodyIdController = TextEditingController(text: template.patternCode ?? '');
    final sms = context.read<SmsProvider>();
    final placeholders = _placeholdersFor(template);
    final result = await showAppSheet<bool>(
      context,
      title: 'ویرایش قالب «${template.label}»',
      bottomOffset: 104,
      child: StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final pal = sheetContext.pal;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                controller: bodyController,
                label: 'متن پیامک',
                maxLines: 5,
                helper: 'متن را ویرایش کنید و متغیرها را با آکولاد وارد کنید؛ مثل {نام مشتری}. نام مجموعه را می‌توانید مستقیم در متن بنویسید.',
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: bodyIdController,
                label: 'BodyID الگوی تأییدشده در پنل ملی‌پیامک',
                keyboardType: TextInputType.number,
                helper: 'شناسه پترن ثبت‌شده در پنل را وارد کنید؛ برای ارسال خدماتی لازم است.',
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final placeholder in placeholders)
                    ActionChip(
                      label: Text(placeholder, style: const TextStyle(fontSize: 10)),
                      onPressed: () {
                        final selection = bodyController.selection;
                        final text = bodyController.text;
                        final start = selection.isValid ? selection.start : text.length;
                        final end = selection.isValid ? selection.end : text.length;
                        bodyController.value = TextEditingValue(
                          text: text.replaceRange(start, end, placeholder),
                          selection: TextSelection.collapsed(offset: start + placeholder.length),
                        );
                        setSheetState(() {});
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: pal.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: pal.primary.withValues(alpha: 0.22)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 17, color: pal.primaryBright),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'دریافت الگو، متن را به قالب شماره‌دار {0}، {1} و… تبدیل می‌کند تا بتوانید آن را در پنل پیامکی ثبت کنید.',
                        style: TextStyle(fontSize: 10.5, color: pal.textSecondary, height: 1.8),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: SoftButton(
                      label: 'دریافت الگو',
                      icon: Icons.copy_rounded,
                      expanded: true,
                      onTap: () async {
                        final pattern = _patternForPanel(bodyController.text, placeholders);
                        await Clipboard.setData(ClipboardData(text: pattern));
                        if (sheetContext.mounted) {
                          AppToast.show(sheetContext, 'الگوی آماده ثبت در پنل کپی شد');
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SolidButton(
                      label: 'ذخیره تغییرات',
                      icon: Icons.save_rounded,
                      height: 44,
                      onPressed: () => Navigator.of(sheetContext).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    if (result == true) {
      final body = bodyController.text.trim();
      await sms.saveTemplate(
        template.copyWith(
          body: body,
          patternCode: bodyIdController.text.trim().isEmpty ? null : bodyIdController.text.trim(),
          patternVariables: _orderedVariablesFor(body, placeholders),
        ),
      );
      if (context.mounted) AppToast.show(context, 'قالب پیامک ذخیره شد');
    }
    bodyController.dispose();
    bodyIdController.dispose();
  }

  /// متن قابل ثبت در پنل را با متغیرهای عددی {0}، {1} و ... می‌سازد.
  /// شماره‌گذاری بر اساس اولین محل استفاده هر متغیر در متن انجام می‌شود.
  List<String> _placeholdersFor(SmsTemplate template) =>
      template.key.startsWith('admin_') ? SmsTemplate.adminPlaceholders : SmsTemplate.placeholders;

  String _patternForPanel(String body, List<String> placeholders) {
    final indexes = <String, int>{};
    return body.replaceAllMapped(RegExp(r'\{[^{}]+\}'), (match) {
      final token = match.group(0)!;
      if (!placeholders.contains(token)) return token;
      final index = indexes.putIfAbsent(token, () => indexes.length);
      return '{$index}';
    });
  }

  /// فهرست متغیرها را با همان ترتیب شماره‌گذاری الگوی کپی‌شده نگه می‌دارد.
  List<String> _orderedVariablesFor(String body, List<String> placeholders) {
    final variables = <String>[];
    for (final match in RegExp(r'\{[^{}]+\}').allMatches(body)) {
      final token = match.group(0)!;
      if (placeholders.contains(token) && !variables.contains(token)) {
        variables.add(token);
      }
    }
    return variables;
  }
}

}

class _NotificationToggles extends StatelessWidget {
  const _NotificationToggles();

  @override
  Widget build(BuildContext context) {
    final provider = context.read<SmsProvider>();
    final settings = provider.dbSettingsNotifications;
    return Column(
      children: [
        AppSwitchRow(
          title: 'پیامک تأیید رزرو',
          description: 'بلافاصله پس از ثبت نوبت ارسال می‌شود.',
          value: settings.confirmationEnabled,
          onChanged: (v) => provider.saveNotifications(settings.copyWith(confirmationEnabled: v)),
          icon: Icons.mark_email_read_outlined,
        ),
        AppSwitchRow(
          title: 'پیامک یادآوری',
          description: 'طبق زمان‌بندی انتخاب‌شده پیش از نوبت ارسال می‌شود.',
          value: settings.reminderEnabled,
          onChanged: (v) => provider.saveNotifications(settings.copyWith(reminderEnabled: v)),
          icon: Icons.alarm_outlined,
        ),
        AppSwitchRow(
          title: 'پیامک لغو نوبت',
          value: settings.cancellationEnabled,
          onChanged: (v) => provider.saveNotifications(settings.copyWith(cancellationEnabled: v)),
          icon: Icons.event_busy_outlined,
        ),
        AppSwitchRow(
          title: 'پیامک جابه‌جایی',
          value: settings.rescheduleEnabled,
          onChanged: (v) => provider.saveNotifications(settings.copyWith(rescheduleEnabled: v)),
          icon: Icons.swap_horiz_rounded,
        ),
      ],
    );
  }
}
