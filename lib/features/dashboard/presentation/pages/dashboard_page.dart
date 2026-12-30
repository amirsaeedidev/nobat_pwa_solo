import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/models/appointment.dart';
import '../../../../data/models/dashboard_stats.dart';
import '../../../../core/models/app_failure.dart';
import '../../../../data/models/report_analytics.dart';
import '../../../../data/models/business_settings.dart';
import '../../../../data/repositories/dashboard_repository.dart';
import '../../../activity_logs/presentation/providers/activity_provider.dart';
import '../../../appointments/presentation/widgets/appointment_tile.dart';
import '../providers/dashboard_provider.dart';
import '../widgets/dashboard_sections.dart';
import '../widgets/dashboard_glass.dart';
import '../widgets/performance_chart.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../widgets/dashboard_insights.dart';
import '../../../settings/presentation/providers/settings_provider.dart';

/// پیشخوان مدیریت — بازسازی صفحه مرجع DateTime.
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<DashboardProvider>();
    return PageScaffold(
      title: 'پیشخوان',
      subtitle: 'نمای کلی عملکرد مجموعه',
      icon: Icons.dashboard_rounded,
      showLogo: true,
      showGlobalSearch: true,
      onClose: () => context.go('/dashboard'),
      onBell: () {
        context.read<NotificationsProvider>().markAllSeen();
        context.push('/activity');
      },
      onProfile: () => context.push('/settings'),
      actions: [
        SoftButton(label: 'گزارش‌ها', icon: Icons.insights_rounded, onTap: () => context.push('/reports')),
        SoftButton(label: 'صفحه رزرو', icon: Icons.public_rounded, onTap: () => context.push('/book')),
      ],
      scrollable: true,
      bottomContentPadding: 100,
      child: Selector<DashboardProvider, (bool, bool, AppFailure?)>(
        selector: (_, p) => (
          p.loading && p.stats == null,
          p.stats == null,
          p.failure,
        ),
        child: const _DashboardLayout(),
        builder: (context, state, child) {
          if (state.$1) {
            return const LoadingState(kind: SkeletonKind.dashboard);
          }
          if (state.$2) {
            return ErrorStateView(
              kind: state.$3?.kind ?? AppErrorKind.fetch,
              description: state.$3?.persianMessage,
              onRetry: provider.load,
            );
          }
          return child!;
        },
      ),
    );
  }
}

/// ساختار کلی ثابت؛ هر بخش داده‌های خودش را مستقلاً دریافت می‌کند.
class _DashboardLayout extends StatelessWidget {
  const _DashboardLayout();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1050),
      curve: Curves.easeOutCubic,
      builder: (context, progress, child) => Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - progress)),
          child: child,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth < 900
                ? const _MobileDashboard()
                : const _DesktopDashboard(),
          ),
          const _DashboardInsightsSection(),
          const SizedBox(height: 8),
          const _DashboardPublicBookingLink(),
          const SizedBox(height: 12),
          const _DashboardRecentActivity(),
        ],
      ),
    );
  }
}

/// بخش لینک رزرو فقط با تغییر تنظیمات مجموعه بازسازی می‌شود.
class _DashboardPublicBookingLink extends StatelessWidget {
  const _DashboardPublicBookingLink();

  @override
  Widget build(BuildContext context) {
    return Selector<SettingsProvider, BusinessSettings?>(
      selector: (_, provider) => provider.settings,
      builder: (context, business, _) {
        final website = business?.website.trim() ?? '';
        final slug = business?.publicSlug.trim() ?? '';
        final baseUrl = website.endsWith('/') ? website.substring(0, website.length - 1) : website;
        final url = baseUrl.isEmpty || slug.isEmpty ? '' : '$baseUrl/book/$slug';
        return _PublicBookingLinkCard(url: url);
      },
    );
  }
}

/// فعالیت‌های اخیر مستقل از رندر سایر بخش‌های پیشخوان به‌روزرسانی می‌شود.
class _DashboardRecentActivity extends StatelessWidget {
  const _DashboardRecentActivity();

  @override
  Widget build(BuildContext context) {
    return Selector<ActivityProvider, List>(
      selector: (_, provider) => provider.recent,
      builder: (context, logs, _) => RecentActivityCard(logs: logs.cast()),
    );
  }
}

// -----------------------------------------------------------------------------
// Selectorهای مستقل بخش‌های پیشخوان.
// -----------------------------------------------------------------------------
class _DashboardHeroStatsSection extends StatelessWidget {
  const _DashboardHeroStatsSection();

  @override
  Widget build(BuildContext context) {
    return Selector<DashboardProvider, (int?, int?, num?, List<WeekdayPerformance>?, StatsPeriod)>(
      // Only fields painted by the hero card are selected. Changes to the
      // status breakdown, customer totals, or upcoming list won't rebuild it.
      selector: (_, p) => (
        p.stats?.totalAppointments,
        p.stats?.completedAppointments,
        p.stats?.totalRevenue,
        p.stats?.weekdayPerformance,
        p.period,
      ),
      builder: (context, data, _) {
        final totalAppointments = data.$1;
        final completedAppointments = data.$2;
        final totalRevenue = data.$3;
        final weekdayPerformance = data.$4;
        if (totalAppointments == null ||
            completedAppointments == null ||
            totalRevenue == null ||
            weekdayPerformance == null) {
          return const SizedBox.shrink();
        }
        return _HeroStatsCard(
          totalAppointments: totalAppointments,
          completedAppointments: completedAppointments,
          totalRevenue: totalRevenue,
          weekdayPerformance: weekdayPerformance,
          period: data.$5,
          onPeriodChanged: context.read<DashboardProvider>().setPeriod,
        );
      },
    );
  }
}

class _DashboardDayStatusSection extends StatelessWidget {
  const _DashboardDayStatusSection();

  @override
  Widget build(BuildContext context) {
    return Selector<DashboardProvider, List<Appointment>>(
      selector: (_, p) => p.dayAppointments,
      builder: (_, appointments, __) => DayStatusCards(appointments: appointments),
    );
  }
}

class _DashboardDayPickerSection extends StatelessWidget {
  const _DashboardDayPickerSection();

  @override
  Widget build(BuildContext context) {
    return Selector<DashboardProvider, DateTime>(
      selector: (_, p) => p.selectedDay,
      builder: (context, selectedDay, _) => _DashboardDayPicker(
        selectedDay: selectedDay,
        onSelected: context.read<DashboardProvider>().selectDay,
      ),
    );
  }
}

class _DashboardSelectedDayAppointmentsSection extends StatelessWidget {
  const _DashboardSelectedDayAppointmentsSection({this.desktop = false});

  final bool desktop;

  @override
  Widget build(BuildContext context) {
    return Selector<DashboardProvider, (DateTime, List<Appointment>)>(
      selector: (_, p) => (p.selectedDay, p.dayAppointments),
      builder: (context, data, _) {
        final appointments = data.$2;
        final content = appointments.isEmpty
            ? _SelectedDayEmptyState(
                description: desktop
                    ? null
                    : 'روز دیگری را انتخاب کنید یا نوبت جدیدی ثبت کنید.',
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final appointment in appointments) ...[
                    AppointmentTile(
                      appointment: appointment,
                      onTap: () => context.push('/appointments/${appointment.id}'),
                      onCustomerTap: () => context.push('/customers/${appointment.customerId}'),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );

        final header = SectionHeader(
          leading: const _DashboardCalendarUserIcon(),
          title: 'نوبت‌های روز انتخاب‌شده',
          actionLabel: 'مشاهده همه',
          onAction: () => context.go('/appointments'),
        );

        if (desktop) {
          return AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 12),
                content,
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: 10),
            content,
          ],
        );
      },
    );
  }
}

class _DashboardStatusBreakdownSection extends StatelessWidget {
  const _DashboardStatusBreakdownSection();

  @override
  Widget build(BuildContext context) {
    return Selector<DashboardProvider, Map<String, int>?>(
      selector: (_, p) => p.stats?.statusBreakdown,
      builder: (_, counts, __) => StatusBreakdownCard(counts: counts ?? const {}),
    );
  }
}

class _DashboardRevenueSection extends StatelessWidget {
  const _DashboardRevenueSection();

  @override
  Widget build(BuildContext context) {
    return Selector<DashboardProvider, List<RevenuePoint>>(
      selector: (_, p) => p.revenueSeries,
      builder: (_, data, __) => RevenueCard(data: data),
    );
  }
}

class _DashboardInsightsSection extends StatelessWidget {
  const _DashboardInsightsSection();

  @override
  Widget build(BuildContext context) {
    return Selector<DashboardProvider, (ReportAnalytics?, bool, ReportAnalyticsFilter)>(
      selector: (_, p) => (p.analytics, p.analyticsError, p.analyticsFilter),
      builder: (context, data, _) {
        final analytics = data.$1;
        if (analytics != null) {
          return DashboardInsights(
            analytics: analytics,
            filter: data.$3,
            onFilterChanged: context.read<DashboardProvider>().setAnalyticsFilter,
          );
        }
        if (data.$2) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: OutlinedButton.icon(
              onPressed: context.read<DashboardProvider>().load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('بارگذاری دوباره آمار مالی'),
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}

// -----------------------------------------------------------------------------
// چیدمان موبایل.
// -----------------------------------------------------------------------------
class _MobileDashboard extends StatelessWidget {
  const _MobileDashboard();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _DashboardHeroStatsSection(),
        const SizedBox(height: 10),
        const _DashboardDayStatusSection(),
        const SizedBox(height: 14),
        GradientCta(
          title: 'ثبت نوبت جدید',
          subtitle: 'رزرو سریع در چند ثانیه',
          onPressed: () => context.push('/appointments/new'),
        ),
        const SizedBox(height: 14),
        const _DashboardDayPickerSection(),
        const SizedBox(height: 18),
        const _DashboardSelectedDayAppointmentsSection(),
        const SizedBox(height: 8),
        SectionHeader(title: 'دسترسی سریع'),
        const SizedBox(height: 10),
        const QuickActionsRow(),
        const SizedBox(height: 18),
        const _DashboardStatusBreakdownSection(),
        const SizedBox(height: 12),
        const _DashboardRevenueSection(),
      ],
    );
  }
}

/// حالت خالی ساده و سبک برای روزهایی که نوبتی ندارند.
class _SelectedDayEmptyState extends StatelessWidget {
  const _SelectedDayEmptyState({this.description});

  final String? description;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        decoration: BoxDecoration(
          color: pal.surfaceAlt,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: pal.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: pal.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
              ),
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedCalendarOff,
                color: pal.primaryBright,
                size: 27,
              ),
            ),
            const SizedBox(height: 11),
            Text(
              'برای این روز نوبتی ثبت نشده است',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: pal.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: 5),
              Text(
                description!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: pal.textSecondary,
                  fontSize: 11.5,
                  height: 1.6,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// آیکون تخت سربرگ نوبت‌های روز انتخاب‌شده.
class _DashboardCalendarUserIcon extends StatelessWidget {
  const _DashboardCalendarUserIcon();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: pal.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: pal.border),
      ),
      child: HugeIcon(
        icon: HugeIcons.strokeRoundedCalendarUser,
        color: pal.primaryBright,
        size: 23,
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// چیدمان دسکتاپ/تبلت.
// -----------------------------------------------------------------------------
class _DesktopDashboard extends StatelessWidget {
  const _DesktopDashboard();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Column(
                children: [
                  const _DashboardHeroStatsSection(),
                  const SizedBox(height: 12),
                  GradientCta(
                    title: 'ثبت نوبت جدید',
                    subtitle: 'رزرو سریع در چند ثانیه',
                    height: 68,
                    compact: true,
                    onPressed: () => context.push('/appointments/new'),
                  ),
                  const SizedBox(height: 12),
                  const QuickActionsRow(),
                ],
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              flex: 4,
              child: Column(
                children: [
                  _DashboardDayStatusSection(),
                  SizedBox(height: 12),
                  _DashboardStatusBreakdownSection(),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const _DashboardDayPickerSection(),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(
              flex: 5,
              child: _DashboardSelectedDayAppointmentsSection(desktop: true),
            ),
            const SizedBox(width: 12),
            const Expanded(
              flex: 4,
              child: _DashboardRevenueSection(),
            ),
          ],
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// کارت اصلی آمار + نمودار (بازسازی دقیق تصویر مرجع)
// -----------------------------------------------------------------------------
class _HeroStatsCard extends StatelessWidget {
  const _HeroStatsCard({
    required this.totalAppointments,
    required this.completedAppointments,
    required this.totalRevenue,
    required this.weekdayPerformance,
    required this.period,
    required this.onPeriodChanged,
  });

  final int totalAppointments;
  final int completedAppointments;
  final num totalRevenue;
  final List<WeekdayPerformance> weekdayPerformance;
  final StatsPeriod period;
  final ValueChanged<StatsPeriod> onPeriodChanged;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final completionRate = totalAppointments == 0
        ? 0
        : (completedAppointments / totalAppointments * 100).round();

    return AppCard(
      radius: AppRadius.xl,
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final periodToggle = PillToggle(
                dense: constraints.maxWidth < 400,
                options: const ['روزانه', 'هفتگی', 'ماهانه'],
                selectedIndex: switch (period) {
                  StatsPeriod.daily => 0,
                  StatsPeriod.weekly => 1,
                  StatsPeriod.monthly => 2,
                },
                onChanged: (i) => onPeriodChanged(switch (i) {
                  0 => StatsPeriod.daily,
                  1 => StatsPeriod.weekly,
                  _ => StatsPeriod.monthly,
                }),
              );
              final heading = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'آمار نوبت‌ها و عملکرد',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: pal.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      TweenAnimationBuilder<double>(
                        key: const ValueKey('dashboard-total'),
                        tween: Tween(begin: 0, end: totalAppointments.toDouble()),
                        duration: const Duration(milliseconds: 850),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => Text(
                          '${FaNum.ofInt(value.round())} نوبت',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: pal.textPrimary,
                            height: 1.3,
                          ),
                        ),
                      ),
                      TrendChip(value: '${FaNum.ofInt(completionRate)}٪', positive: true),
                    ],
                  ),
                ],
              );

              // عنوان و آمار در لبه بالایی کارت، سمت راست؛ انتخاب بازه در سمت چپ.
              if (constraints.maxWidth < 330) {
                return Directionality(
                  textDirection: TextDirection.rtl,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(alignment: Alignment.centerLeft, child: periodToggle),
                      const SizedBox(height: 10),
                      heading,
                    ],
                  ),
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                textDirection: TextDirection.ltr,
                children: [
                  periodToggle,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Directionality(
                        textDirection: TextDirection.rtl,
                        child: heading,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final completed = StatTile(
                label: 'نوبت‌ها',
                value: '${FaNum.ofInt(totalAppointments)} نوبت',
                icon: Icons.assignment_turned_in_rounded,
                tint: pal.primaryBright,
                background: pal.surfaceAlt.withValues(alpha: 0.55),
                borderColor: pal.borderStrong.withValues(alpha: 0.6),
              );
              final revenue = StatTile(
                label: 'درآمد',
                value: Fmt.compactMoneyShort(totalRevenue),
                icon: Icons.account_balance_wallet_rounded,
                tint: pal.success,
                background: pal.successSoft,
                borderColor: pal.success.withValues(alpha: 0.28),
                valueSize: 13.5,
              );
              if (constraints.maxWidth < 270) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [completed, const SizedBox(height: 8), revenue],
                );
              }
              return Row(
                children: [
                  Expanded(child: completed),
                  const SizedBox(width: 10),
                  Expanded(child: revenue),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: pal.primary.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 5),
              Text('حجم نوبت', style: TextStyle(fontSize: 9.5, color: pal.textMuted)),
              const SizedBox(width: 16),
              Container(width: 15, height: 2.5, decoration: BoxDecoration(color: pal.accentGlow, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 5),
              Text('درآمد', style: TextStyle(fontSize: 9.5, color: pal.textMuted)),
            ],
          ),
          const SizedBox(height: 4),
          PerformanceChart(
            
            data: weekdayPerformance,
            height: 208,
            onPointTap: (point) {
              showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: Text(point.label, textAlign: TextAlign.right),
                  content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('تعداد نوبت‌ها: ${FaNum.ofInt(point.count)}'),
                    const SizedBox(height: 6),
                    Text('درآمد: ${Fmt.money(point.revenue)}'),
                  ]),
                  actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('بستن'))],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}


/// انتخابگر هفت‌روزه پیشخوان؛ روز جاری در شروع انتخاب می‌شود.
class _DashboardDayPicker extends StatelessWidget {
  const _DashboardDayPicker({required this.selectedDay, required this.onSelected});
  final DateTime selectedDay;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day).subtract(const Duration(days: 3));
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        reverse: true,
        itemCount: 7,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final day = start.add(Duration(days: index));
          final jalali = JalaliDate.fromDateTime(day);
          final selected = day.year == selectedDay.year && day.month == selectedDay.month && day.day == selectedDay.day;
          return Semantics(
            button: true, selected: selected,
            label: '${jalali.weekdayName} ${FaNum.ofInt(jalali.day)}',
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => onSelected(day),
              child: DashboardGlassClip(
                radius: 18,
                child: LiquidGlassLayer(
                  settings: DashboardGlassStyle.settings(context),
                  defaultAppearance: DashboardGlassStyle.appearance(context),
                  child: LiquidGlass(
                    shape: const LiquidRoundedSuperellipse(borderRadius: 18),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      width: 66,
                      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 5),
                      decoration: BoxDecoration(
                        gradient: selected ? pal.primaryGradient : null,
                        color: selected
                            ? null
                            : DashboardGlassStyle.surface(context, darkAlpha: 0.10),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: selected
                              ? pal.primaryBright.withValues(alpha: 0.9)
                              : pal.border.withValues(alpha: DashboardGlassStyle.borderAlpha(context)),
                        ),
                        boxShadow: selected
                            ? AppShadows.glow(pal.primary, opacity: 0.18, blur: 12)
                            : const [],
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(
                          jalali.weekdayName.length > 3
                              ? jalali.weekdayName.substring(0, 3)
                              : jalali.weekdayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? Colors.white.withValues(alpha: 0.9)
                                : pal.textMuted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          FaNum.ofInt(jalali.day),
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: selected ? Colors.white : pal.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          jalali.monthName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9,
                            color: selected
                                ? Colors.white.withValues(alpha: 0.82)
                                : pal.textMuted,
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// لینک رزرو عمومی در انتهای پیشخوان؛ مقدار از تنظیمات واقعی مجموعه می‌آید.
class _PublicBookingLinkCard extends StatelessWidget {
  const _PublicBookingLinkCard({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final available = url.isNotEmpty;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(children: [
        Icon(Icons.link_rounded, color: pal.primaryBright, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('لینک رزرو عمومی', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: pal.textPrimary)),
          const SizedBox(height: 3),
          InkWell(
            onTap: !available ? null : () async {
              await Clipboard.setData(ClipboardData(text: url));
              if (context.mounted) AppToast.show(context, 'لینک رزرو کپی شد');
            },
            child: Text(available ? url : 'لینک رزرو هنوز در تنظیمات ثبت نشده است',
              textDirection: TextDirection.ltr, textAlign: TextAlign.right, maxLines: 1,
              overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: pal.textMuted)),
          ),
        ])),
        IconButton(
          tooltip: 'کپی لینک',
          visualDensity: VisualDensity.compact,
          onPressed: !available ? null : () async {
            await Clipboard.setData(ClipboardData(text: url));
            if (context.mounted) AppToast.show(context, 'لینک رزرو کپی شد');
          },
          icon: Icon(Icons.copy_rounded, color: available ? pal.primaryBright : pal.textMuted, size: 19),
        ),
      ]),
    );
  }
}
