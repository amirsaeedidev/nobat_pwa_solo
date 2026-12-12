import 'package:flutter/material.dart';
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

/// مدیریت قالب‌های پیامک و زمان‌بندی یادآوری‌ها.
class SmsTemplatesPage extends StatelessWidget {
  const SmsTemplatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SmsProvider>();
    final pal = context.pal;

    return PageScaffold(
      title: 'قالب‌های پیامک',
      subtitle: 'ویرایش متن‌ها و افزودن متغیرهای پویا',
      icon: Icons.article_rounded,
      showBackButton: true,
      actions: [
        SoftButton(label: 'الگوهای پنل', icon: Icons.rule_folder_outlined, onTap: () => _manageProviderBodies(context)),
        SoftButton(label: 'تنظیمات پنل', icon: Icons.settings_rounded, onTap: () => context.push('/sms/settings')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(title: 'یادآوری خودکار', subtitle: 'زمان ارسال یادآوری پیش از نوبت'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final hours in const [24, 12, 2])
                      GestureDetector(
                        onTap: () {
                          final current = [...provider.dbSettingsNotifications.reminderHours];
                          final updated = current.contains(hours)
                              ? current.where((h) => h != hours).toList()
                              : ([...current, hours]..sort((a, b) => b.compareTo(a)));
                          provider.saveNotifications(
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
                  'با کلیک روی هر بازه، زمان ارسال یادآوری فعال یا غیرفعال می‌شود.',
                  style: TextStyle(fontSize: 10.5, color: pal.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final template in provider.templates) ...[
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
                            Text(
                              template.label,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: pal.textPrimary),
                            ),
                            Text(
                              template.hasPattern
                                  ? '${template.isEnabled ? 'فعال' : 'غیرفعال'} • الگوی ملی‌پیامک: ${FaNum.convert(template.patternCode!)}'
                                  : (template.isEnabled ? 'فعال' : 'غیرفعال'),
                              style: TextStyle(
                                fontSize: 10,
                                color: template.isEnabled ? pal.success : pal.textMuted,
                              ),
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
                    child: Text(
                      template.body,
                      style: TextStyle(fontSize: 11, color: pal.textSecondary, height: 1.9),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(title: 'متغیرهای قابل استفاده'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final placeholder in SmsTemplate.placeholders)
                      StatusBadge(label: placeholder, color: pal.purple, dense: true),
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
                const SectionHeader(title: 'تنظیمات اطلاع‌رسانی'),
                const SizedBox(height: 8),
                _NotificationToggles(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editTemplate(BuildContext context, SmsTemplate template) async {
    final bodyController = TextEditingController(text: template.body);
    final codeController = TextEditingController(text: template.patternCode ?? '');
    final variablesController = TextEditingController(text: template.patternVariables.map(SmsTemplate.variableLabel).join(', '));
    final sms = context.read<SmsProvider>();
    final pal = context.pal;
    final result = await showAppSheet<bool>(
      context,
      title: 'ویرایش قالب «${template.label}»',
      child: StatefulBuilder(builder: (sheetContext, setSheetState) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              controller: bodyController,
              label: 'متن پیامک (حالت متن آزاد)',
              maxLines: 5,
              helper: 'متغیرها را با آکولاد وارد کنید، مانند {نام مشتری}',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final placeholder in SmsTemplate.placeholders)
                  ActionChip(
                    label: Text(placeholder, style: const TextStyle(fontSize: 10)),
                    onPressed: () => bodyController.text = '${bodyController.text} $placeholder',
                  ),
              ],
            ),
            const Divider(height: 26),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'الگوی خدماتی ملی‌پیامک (حالت پترن)',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pal.textPrimary),
                  ),
                ),
                SoftButton(
                  label: 'دریافت الگوها',
                  icon: Icons.cloud_download_outlined,
                  dense: true,
                  onTap: () async {
                    await sms.loadProviderBodies();
                    if (!sheetContext.mounted) return;
                    final selected = await _pickBody(sheetContext, sms, bodyController, codeController, variablesController);
                    if (selected != null) setSheetState(() {});
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppTextField(
              controller: codeController,
              label: 'کد الگو (BodyID)',
              hint: 'مثلاً ۱۲۳۴۵۶',
              icon: Icons.pin_outlined,
              numericFa: true,
              helper: 'برای ارسال خدماتی، الگوی تأییدشده را از پنل انتخاب یا کد آن را وارد کنید.',
            ),
            const SizedBox(height: 10),
            AppTextField(
              controller: variablesController,
              label: 'متغیرهای الگو به ترتیب',
              hint: '{نام مشتری}, {تاریخ نوبت}, {ساعت نوبت}',
              icon: Icons.list_alt_rounded,
              helper: 'نام متغیرها را دقیقاً به ترتیب {0}، {1} و … در متن پترن وارد کنید؛ با کاما جدا کنید. ترتیب اشتباه باعث رد ارسال می‌شود.',
            ),
            const SizedBox(height: 12),
            SoftButton(
              label: 'درج الگوی جدید در پنل ملی‌پیامک',
              icon: Icons.add_circle_outline_rounded,
              onTap: () => _addProviderBody(context, sms),
            ),
          ],
        );
      }),
    );
    if (result == true) {
      final code = codeController.text.trim();
      final variables = variablesController.text
          .split(RegExp(r'[,،]'))
          .map((value) => SmsTemplate.variableKeyFromLabel(value.trim()))
          .where((value) => value.isNotEmpty)
          .toList(growable: false);
      await sms.saveTemplate(template.copyWith(
        body: bodyController.text.trim(),
        patternCode: code.isEmpty ? null : code,
        clearPatternCode: code.isEmpty,
        patternVariables: variables,
      ));
      if (context.mounted) {
        AppToast.show(context, 'قالب پیامک ذخیره شد');
      }
    }
    bodyController.dispose();
    codeController.dispose();
    variablesController.dispose();
  }

  Future<MelipayamakBody?> _pickBody(
    BuildContext context,
    SmsProvider sms,
    TextEditingController bodyController,
    TextEditingController codeController,
    TextEditingController variablesController,
  ) async {
    if (!context.mounted) return null;
    final approvedBodies = sms.bodies.where((body) => body.isApproved).toList(growable: false);
    if (approvedBodies.isEmpty) {
      AppToast.show(context, 'الگوی تأییدشده‌ای در پنل وجود ندارد؛ ابتدا الگو را ثبت و تأیید کنید.', success: false);
      return null;
    }
    return showModalBottomSheet<MelipayamakBody>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final pal = sheetContext.pal;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(14),
            children: [
              const Text('انتخاب الگوی ملی‌پیامک', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final body in approvedBodies)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    body.isApproved ? Icons.verified_rounded : Icons.hourglass_top_rounded,
                    color: body.isApproved ? pal.success : pal.warning,
                  ),
                  title: Text('${body.title} • ${FaNum.ofInt(body.bodyId)}', style: const TextStyle(fontSize: 12.5)),
                  subtitle: Text('${body.statusLabel}\n${body.body}', style: const TextStyle(fontSize: 10.5)),
                  isThreeLine: true,
                  onTap: () {
                    final indexes = RegExp(r'\{(\d+)\}')
                        .allMatches(body.body)
                        .map((match) => int.parse(match.group(1)!))
                        .toSet()
                        .toList()
                      ..sort();
                    if (indexes.isEmpty ||
                        indexes.length > SmsTemplate.patternVariableLabels.length ||
                        indexes.asMap().entries.any((entry) => entry.key != entry.value)) {
                      AppToast.show(
                        context,
                        'شماره متغیرهای پترن باید از {0} شروع شود و بدون فاصله ادامه پیدا کند؛ حداکثر ۱۴ متغیر پشتیبانی می‌شود.',
                        success: false,
                      );
                      return;
                    }
                    final suggestedByTemplate = <String, List<String>>{
                      'confirmation': const [
                        'customer_name', 'service_name', 'appointment_date',
                        'appointment_time', 'tracking_code', 'business_name',
                      ],
                      'pending_review': const [
                        'customer_name', 'service_name', 'appointment_date',
                        'appointment_time', 'tracking_code', 'business_name',
                      ],
                      'reminder': const [
                        'customer_name', 'service_name', 'appointment_date',
                        'appointment_time', 'reminder_period', 'business_name',
                      ],
                      'cancellation': const [
                        'customer_name', 'service_name', 'appointment_date',
                        'appointment_time',
                      ],
                      'reschedule': const [
                        'customer_name', 'service_name', 'old_date', 'old_time',
                        'new_date', 'new_time', 'business_name',
                      ],
                      'rejection': const [
                        'customer_name', 'service_name', 'appointment_date',
                        'appointment_time', 'reason', 'business_name',
                      ],
                      'custom': const [
                        'customer_name', 'custom_text', 'business_name',
                      ],
                    };
                    final suggested =
                        suggestedByTemplate[template.key] ??
                        const ['customer_name', 'custom_text', 'business_name'];
                    if (indexes.length > suggested.length) {
                      AppToast.show(
                        context,
                        'این الگو برای این رویداد متغیرهای بیشتری دارد؛ ترتیب متغیرها را دستی وارد کنید.',
                        success: false,
                      );
                      return;
                    }
                    bodyController.text = body.body;
                    codeController.text = body.bodyId.toString();
                    variablesController.text =
                        suggested.take(indexes.length).map(SmsTemplate.variableLabel).join(', ');
                    Navigator.pop(sheetContext, body);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addProviderBody(BuildContext context, SmsProvider sms) async {
    final titleController = TextEditingController();
    final bodyController = TextEditingController();
    final confirmed = await showAppSheet<bool>(
      context,
      title: 'درج الگوی خدماتی در پنل',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: titleController,
            label: 'عنوان الگو (حداکثر ۵۰ کاراکتر)',
            icon: Icons.title_rounded,
          ),
          const SizedBox(height: 10),
          AppTextField(
            controller: bodyController,
            label: 'متن الگو',
            hint: 'مشتری گرامی، نوبت شما در {0} ساعت {1} ثبت شد.',
            maxLines: 4,
            helper: 'فقط شماره‌های لاتین و پیوسته {0} تا {19} مجاز است. لینک ثابت سایت باید انتهای متن باشد.',
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      titleController.dispose();
      bodyController.dispose();
      return;
    }
    try {
      await sms.addProviderBody(title: titleController.text.trim(), body: bodyController.text.trim());
      if (context.mounted) AppToast.show(context, 'الگو ثبت شد و در انتظار تأیید ملی‌پیامک است');
    } catch (error) {
      if (context.mounted) {
        AppToast.showError(context, error, fallback: 'درج الگو ناموفق بود');
      }
    }
    titleController.dispose();
    bodyController.dispose();
  }

  Future<void> _manageProviderBodies(BuildContext context) async {
    final sms = context.read<SmsProvider>();
    await sms.loadProviderBodies();
    if (!context.mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final pal = sheetContext.pal;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(14),
            children: [
              Row(
                children: [
                  const Expanded(child: Text('الگوهای پنل ملی‌پیامک', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
                  SoftButton(label: 'به‌روزرسانی', icon: Icons.refresh_rounded, dense: true, onTap: () async {
                    await sms.loadProviderBodies();
                    if (sheetContext.mounted) Navigator.pop(sheetContext);
                  }),
                ],
              ),
              const SizedBox(height: 8),
              if (sms.error != null)
                Text(sms.error!, style: TextStyle(fontSize: 11, color: pal.danger, height: 1.7)),
              if (sms.loadingBodies)
                const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2.4))),
              if (!sms.loadingBodies && sms.bodies.isEmpty && sms.error == null)
                const Text('الگویی در پنل ثبت نشده است.', style: TextStyle(fontSize: 11.5)),
              for (final body in sms.bodies)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    body.isApproved ? Icons.verified_rounded : Icons.hourglass_top_rounded,
                    color: body.isApproved ? pal.success : pal.warning,
                  ),
                  title: Text('${body.title} • ${FaNum.ofInt(body.bodyId)}', style: const TextStyle(fontSize: 12.5)),
                  subtitle: Text('${body.statusLabel}\n${body.body}', style: const TextStyle(fontSize: 10.5)),
                  isThreeLine: true,
                  trailing: IconButton(
                    tooltip: 'حذف الگو از پنل',
                    icon: Icon(Icons.delete_outline_rounded, color: pal.danger, size: 20),
                    onPressed: () async {
                      try {
                        await sms.deleteProviderBody(body.bodyId);
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                      } catch (error) {
                        if (sheetContext.mounted) {
                          AppToast.showError(sheetContext, error, fallback: 'حذف الگو ناموفق بود');
                        }
                      }
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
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
          title: 'پیامک دریافت درخواست در انتظار بررسی',
          description: 'برای رزروهایی که رسید یا تأیید مدیر لازم دارند.',
          value: settings.pendingEnabled,
          onChanged: (v) => provider.saveNotifications(settings.copyWith(pendingEnabled: v)),
          icon: Icons.hourglass_top_rounded,
        ),
        AppSwitchRow(
          title: 'پیامک لغو نوبت',
          value: settings.cancellationEnabled,
          onChanged: (v) => provider.saveNotifications(settings.copyWith(cancellationEnabled: v)),
          icon: Icons.event_busy_outlined,
        ),
        AppSwitchRow(
          title: 'پیامک عدم تأیید رزرو',
          description: 'وقتی درخواست نوبت توسط مجموعه رد می‌شود.',
          value: settings.rejectionEnabled,
          onChanged: (v) => provider.saveNotifications(settings.copyWith(rejectionEnabled: v)),
          icon: Icons.event_busy_rounded,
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
