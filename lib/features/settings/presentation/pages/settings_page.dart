import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/repositories/supabase_auth_repository.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../providers/settings_provider.dart';
import '../providers/business_settings_provider.dart';

/// مرکز تنظیمات؛ دسترسی به همه پیکربندی‌ها و ماژول‌های مدیریتی.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsProvider>();
    context.select<SettingsProvider, Object?>((p) => (p.settings, p.loading, p.paletteId, p.formThemeId));
    final pal = context.pal;
    final business = settings.settings;
    final businessLogoUrl = context.select<BusinessSettingsProvider, String?>((p) => p.settings?.logoUrl);

    final items = <_SettingEntry>[
      _SettingEntry('تعویض تم', 'انتخاب تم کلی برنامه و تم مستقل فرم‌ها', HugeIcons.strokeRoundedPaintBrush01, pal.primaryBright, '/settings/appearance'),
      _SettingEntry('اطلاعات مجموعه', 'نام، تماس، آدرس و شبکه‌های اجتماعی', HugeIcons.strokeRoundedStore01, pal.primaryBright, '/settings/business'),
      _SettingEntry('گالری مجموعه', 'آپلود، حذف و مرتب‌سازی عکس‌های فرم رزرو', HugeIcons.strokeRoundedImage01, pal.purple, '/settings/gallery'),
      _SettingEntry('ساعات کاری و تعطیلات', 'مدیریت شیفت‌ها و روزهای تعطیل', HugeIcons.strokeRoundedClock01, pal.accentGlow, '/settings/hours'),
      _SettingEntry('قواعد رزرو', 'تنظیمات فرم رزرو آنلاین', HugeIcons.strokeRoundedSettings02, pal.success, '/settings/rules'),
      _SettingEntry('تنظیمات پیامک', 'پنل پیامک، قالب‌ها و یادآوری', HugeIcons.strokeRoundedMessage01, pal.purple, '/sms/settings'),
      _SettingEntry('اطلاع‌رسانی', 'پیامک‌های خودکار و زمان‌بندی', HugeIcons.strokeRoundedNotification01, pal.warning, '/settings/notifications'),
      _SettingEntry('موقعیت مکانی', 'نقشه، مختصات و آدرس', HugeIcons.strokeRoundedLocation01, pal.danger, '/settings/location'),
      _SettingEntry('مدیریت خدمات', 'خدمات، قیمت و زمان‌بندی', HugeIcons.strokeRoundedScissor, pal.primaryBright, '/services'),
      _SettingEntry('اتصال فرم Cloudflare', 'شناسه اتصال فرم رزرو خارجی', HugeIcons.strokeRoundedCloud, pal.success, '/settings/link'),
      _SettingEntry('گزارش فعالیت‌ها', 'ردگیری رویدادهای سیستم', HugeIcons.strokeRoundedActivity01, pal.textSecondary, '/activity'),
    ];

    return PageScaffold(
      title: 'تنظیمات',
      subtitle: 'پیکربندی کامل مجموعه',
      bottomContentPadding: 104,
      actions: [
        if (context.select<SupabaseAuthRepository?, String?>((p) => p?.currentUser?.id) != null)
          GestureDetector(
            onTap: () async {
              await context.read<SupabaseAuthRepository>().signOut();
              if (context.mounted) AppToast.show(context, 'از حساب خارج شدید');
            },
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              HugeIcon(icon: HugeIcons.strokeRoundedLogout01, size: 17, color: pal.textPrimary),
              const SizedBox(width: 6),
              Text('خروج از حساب', style: TextStyle(fontSize: 11, color: pal.textPrimary)),
            ]),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            gradient: LinearGradient(
              colors: [pal.primary.withValues(alpha: 0.22), pal.surface],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: pal.surfaceAlt,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: pal.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: businessLogoUrl != null && businessLogoUrl.trim().isNotEmpty
                      ? Image.network(
                          businessLogoUrl,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => AvatarBadge(
                            name: business?.name ?? 'مجموعه',
                            size: 52,
                            color: pal.primaryBright,
                          ),
                        )
                      : AvatarBadge(
                          name: business?.name ?? 'مجموعه',
                          size: 52,
                          color: pal.primaryBright,
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        business?.name ?? 'مجموعه',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: pal.textPrimary),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          HugeIcon(icon: HugeIcons.strokeRoundedCheckmarkCircle02, size: 12, color: pal.success),
                          const SizedBox(width: 4),
                          Expanded(child: Text(
                            'پنل پیامک: ${settings.smsProvider.status.label}',
                            style: TextStyle(fontSize: 10, color: pal.success),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          )),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    CountPill(value: context.select<NotificationsProvider, int>((p) => p.unreadCount)),
                    const SizedBox(height: 6),
                    Text('نسخه ۱٫۰٫۰', style: TextStyle(fontSize: 9.5, color: pal.textMuted)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final columns = width >= 1100 ? 3 : (width >= 700 ? 2 : 1);
              final itemWidth = (width - 10 * (columns - 1)) / columns;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final item in items)
                    SizedBox(
                      width: itemWidth,
                      child: AppCard(
                        onTap: () => context.push(item.route),
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: item.color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: item.color.withValues(alpha: 0.28)),
                              ),
                              alignment: Alignment.center,
                              child: HugeIcon(icon: item.icon, color: item.color, size: 18),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: pal.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    item.subtitle,
                                    style: TextStyle(fontSize: 10, color: pal.textMuted, height: 1.6),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            HugeIcon(icon: HugeIcons.strokeRoundedArrowLeft01, size: 18, color: pal.textMuted),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SettingEntry {
  const _SettingEntry(this.title, this.subtitle, this.icon, this.color, this.route);

  final String title;
  final String subtitle;
  final List<List<dynamic>> icon;
  final Color color;
  final String route;
}
