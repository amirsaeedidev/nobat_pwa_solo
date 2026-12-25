import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/activity_tile.dart';
import '../../../../core/widgets/app_card.dart';
import 'dashboard_glass.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../data/models/activity_log.dart';
import '../../../../data/models/appointment.dart';
import '../../../../data/models/dashboard_stats.dart';
import '../../../../data/models/enums.dart';
import '../../../reports/presentation/widgets/revenue_chart.dart';

/// ردیف شاخص‌های کلیدی (تعداد نوبت امروز، درآمد، مشتریان، پرسنل).
class KpiGrid extends StatelessWidget {
  const KpiGrid({super.key, required this.stats, this.compact = false});

  final DashboardStats stats;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final items = [
      _Kpi(label: 'نوبت‌ها', value: stats.totalAppointments, formatValue: (v) => FaNum.ofInt(v.round()), icon: Icons.event_note_rounded, color: pal.primaryBright),
      _Kpi(label: 'درآمد', value: stats.totalRevenue.toDouble(), formatValue: Fmt.compactMoney, icon: Icons.account_balance_wallet_rounded, color: pal.success),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = 2;
        final spacing = compact ? 8.0 : 10.0;
        final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: AppCard(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 10 : 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconTile(icon: item.icon, color: item.color, size: compact ? 26 : 30, radius: 9),
                          const Spacer(),
                          Icon(Icons.trending_up_rounded, size: 12, color: pal.success),
                        ],
                      ),
                      SizedBox(height: compact ? 8 : 10),
                      TweenAnimationBuilder<double>(
                        key: ValueKey('kpi-${item.label}-${item.value}'),
                        tween: Tween(begin: 0, end: item.value.toDouble()),
                        duration: const Duration(milliseconds: 900),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => Text(
                          item.formatValue(value),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: compact ? 13 : 15,
                            fontWeight: FontWeight.w800,
                            color: pal.textPrimary,
                          ),
                        ),
                      ),
                      Text(item.label, style: TextStyle(fontSize: 10, color: pal.textMuted)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Kpi {
  const _Kpi({required this.label, required this.value, required this.formatValue, required this.icon, required this.color});

  final String label;
  final num value;
  final String Function(double) formatValue;
  final IconData icon;
  final Color color;
}

/// دسترسی سریع به اقدامات اصلی.
class QuickActionsRow extends StatelessWidget {
  const QuickActionsRow({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final actions = [
      ('نوبت جدید', HugeIcons.strokeRoundedAdd01, pal.primaryBright, '/appointments/new'),
      ('مشتری جدید', HugeIcons.strokeRoundedUser, pal.success, '/customers/new'),
      ('خدمت جدید', HugeIcons.strokeRoundedScissor, pal.purple, '/services/new'),
      ('تقویم', HugeIcons.strokeRoundedCalendarCheckIn01, pal.accentGlow, '/calendar'),
      ('گزارش‌ها', HugeIcons.strokeRoundedChartColumnDots, pal.warning, '/reports'),
      ('صفحه رزرو', HugeIcons.strokeRoundedHome01, pal.info, '/book'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final action in actions) ...[
            Semantics(
              button: true,
              label: action.$1,
              child: DashboardGlassClip(
                radius: 18,
                child: LiquidGlassLayer(
                  settings: DashboardGlassStyle.settings(context),
          defaultAppearance: DashboardGlassStyle.appearance(context),
                  child: LiquidGlass(
                    shape: const LiquidRoundedSuperellipse(borderRadius: 18),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => context.push(action.$4),
                        child: Container(
                          width: 96,
                          padding: const EdgeInsets.fromLTRB(8, 12, 8, 11),
                          decoration: BoxDecoration(
                            color: DashboardGlassStyle.surface(context, darkAlpha: 0.12),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: action.$3.withValues(alpha: DashboardGlassStyle.borderAlpha(context)),
                            ),
                            gradient: isDark
                                ? LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      action.$3.withValues(alpha: 0.08),
                                      pal.surface.withValues(alpha: 0.06),
                                    ],
                                  )
                                : null,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      action.$3.withValues(alpha: isDark ? 0.20 : 0.12),
                                      action.$3.withValues(alpha: isDark ? 0.10 : 0.06),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: action.$3.withValues(alpha: 0.34),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: action.$3.withValues(alpha: isDark ? 0.14 : 0.08),
                                      blurRadius: 12,
                                      spreadRadius: -4,
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: HugeIcon(
                                  icon: action.$2,
                                  color: action.$3,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(height: 9),
                              Text(
                                action.$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: pal.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

/// چهار شاخص وضعیت نوبت‌های تاریخ انتخاب‌شده با آیکون‌های شیشه‌ای.
class DayStatusCards extends StatelessWidget {
  const DayStatusCards({super.key, required this.appointments});
  final List<Appointment> appointments;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = <(String, int, Color, List<List>)>[
      (
        'در انتظار',
        appointments.where((a) => a.status == AppointmentStatus.pending).length,
        const Color(0xFFF59E0B),
        HugeIcons.strokeRoundedCalendarClock,
      ),
      (
        'تأییدشده',
        appointments.where((a) => a.status == AppointmentStatus.confirmed).length,
        const Color(0xFF16A34A),
        HugeIcons.strokeRoundedCalendarCheck,
      ),
      (
        'تکمیل‌شده',
        appointments.where((a) => a.status == AppointmentStatus.completed).length,
        const Color(0xFF2563EB),
        HugeIcons.strokeRoundedUserCheck01,
      ),
      (
        'لغوشده',
        appointments.where((a) => a.status == AppointmentStatus.cancelled).length,
        const Color(0xFFDC2626),
        HugeIcons.strokeRoundedCalendarRemove01,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 6.0;
        final width = (constraints.maxWidth - spacing * 3) / 4;
        return LiquidGlassLayer(
          settings: DashboardGlassStyle.settings(context),
          defaultAppearance: DashboardGlassStyle.appearance(context),
          child: Row(
            children: [
              for (var index = 0; index < items.length; index++) ...[
                if (index > 0) const SizedBox(width: spacing),
                SizedBox(
                  width: width,
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey('day-status-${items[index].$1}-${items[index].$2}'),
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: Duration(milliseconds: 500 + index * 75),
                    curve: Curves.easeOutCubic,
                    builder: (context, progress, child) => Opacity(
                      opacity: progress,
                      child: Transform.translate(
                        offset: Offset(0, 7 * (1 - progress)),
                        child: child,
                      ),
                    ),
                    child: Semantics(
                      label: '${items[index].$1}: ${FaNum.ofInt(items[index].$2)}',
                      child: AppCard(
                        radius: 16,
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
                        color: items[index].$3.withValues(alpha: isDark ? 0.18 : 0.11),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DashboardGlassClip(
                              radius: 12,
                              child: LiquidGlass(
                                shape: const LiquidRoundedSuperellipse(borderRadius: 12),
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        items[index].$3.withValues(alpha: isDark ? 0.25 : 0.16),
                                        items[index].$3.withValues(alpha: isDark ? 0.11 : 0.07),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: items[index].$3.withValues(alpha: 0.42),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: items[index].$3.withValues(alpha: isDark ? 0.16 : 0.09),
                                        blurRadius: 10,
                                        spreadRadius: -4,
                                      ),
                                    ],
                                  ),
                                  child: HugeIcon(
                                    icon: items[index].$4,
                                    color: items[index].$3,
                                    size: 21,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              FaNum.ofInt(items[index].$2),
                              maxLines: 1,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: items[index].$3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              items[index].$1,
                              maxLines: 1,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                                color: pal.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// کارت آمار وضعیت نوبت‌ها با نمودار دایره‌ای.
class StatusBreakdownCard extends StatelessWidget {
  const StatusBreakdownCard({super.key, required this.counts});

  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(title: 'وضعیت نوبت‌ها'),
          const SizedBox(height: 8),
          Center(child: StatusDonut(counts: counts, size: 136, useGlassLegend: true)),
        ],
      ),
    );
  }
}

/// کارت درآمد ماهانه.
class RevenueCard extends StatelessWidget {
  const RevenueCard({super.key, required this.data, this.showHeaderAction = true});

  final List<RevenuePoint> data;
  final bool showHeaderAction;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final total = data.fold<num>(0, (sum, p) => sum + p.value);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'روند درآمد',
            subtitle: 'شش ماه اخیر',
            actionLabel: showHeaderAction ? 'گزارش کامل' : null,
            onAction: () => context.push('/reports'),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.payments_rounded, size: 16, color: pal.success),
              const SizedBox(width: 6),
              Expanded(child: Text(
                Fmt.money(total), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: pal.textPrimary),
              )),
            ],
          ),
          const SizedBox(height: 12),
          RevenueBarChart(data: data, height: 160),
        ],
      ),
    );
  }
}

/// کارت فعالیت‌های اخیر.
class RecentActivityCard extends StatelessWidget {
  const RecentActivityCard({super.key, required this.logs, this.maxItems = 4});

  final List<ActivityLog> logs;
  final int maxItems;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'فعالیت‌های اخیر',
            actionLabel: 'مشاهده همه',
            onAction: () => context.push('/activity'),
          ),
          const SizedBox(height: 6),
          for (final log in logs.take(maxItems)) ActivityTile(log: log, dense: true),
        ],
      ),
    );
  }
}
