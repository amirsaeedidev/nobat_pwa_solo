import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_chart.dart';
import '../../../../data/models/report_analytics.dart';
import '../../../../data/models/enums.dart';
import '../../../../core/widgets/app_card.dart';

/// نمودارها و شاخص‌های داشبورد از مدل گزارش مشترک تغذیه می‌شوند.
class DashboardInsights extends StatelessWidget {
  const DashboardInsights({super.key, required this.analytics, required this.filter, required this.onFilterChanged});
  final ReportAnalytics analytics;
  final ReportAnalyticsFilter filter;
  final ValueChanged<ReportAnalyticsFilter> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    const bookingSources = <String, String>{'admin': 'تأیید ادمین', 'public_form': 'فرم رزرو'};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 20),
      SectionHeader(title: 'تحلیل مالی و عملکرد یک ماه اخیر', subtitle: 'گزارش عملکرد و وضعیت مالی در یک ماه اخیر · ${analytics.range.label}'),
      const SizedBox(height: 10),
      LayoutBuilder(builder: (context, c) {
        const cols = 2;
        return GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: cols, mainAxisSpacing: 10, crossAxisSpacing: 10,
          childAspectRatio: c.maxWidth < 360 ? 1.45 : 1.7,
          children: [
            _MetricTile('درآمد خالص', Fmt.compactMoneyShort(analytics.netRevenue), pal.success, HugeIcons.strokeRoundedMoneyReceive01),
            _MetricTile('وصول‌شده', Fmt.compactMoneyShort(analytics.collectedRevenue), pal.info, HugeIcons.strokeRoundedMoneyBag01),
            _MetricTile('سود خالص', Fmt.compactMoneyShort(analytics.netProfit), pal.primary, HugeIcons.strokeRoundedChartColumnDots),
            _MetricTile('هزینه‌ها', Fmt.compactMoneyShort(analytics.cost), pal.danger, HugeIcons.strokeRoundedCreditCard),
          ]);
      }),
      // Keep a clear 20px separation between the financial metrics and combined filters.
      const SizedBox(height: 20),
      AppCard(padding: const EdgeInsets.fromLTRB(18, 18, 18, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('فیلترهای ترکیبی', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth < 360 ? c.maxWidth : (c.maxWidth - 10) / 2;
          return Wrap(spacing: 10, runSpacing: 10, children: [
            SizedBox(width: w, child: _select<String>(context, 'خدمت', filter.serviceId,
              analytics.services.where((e) => e.serviceId.isNotEmpty).map((e) => DropdownMenuItem(value: e.serviceId, child: Text(e.name, overflow: TextOverflow.ellipsis))).toList(),
              (v) => onFilterChanged(filter.copyWith(serviceId: v, clearService: v == null)))),
            SizedBox(width: w, child: _select<AppointmentStatus>(context, 'وضعیت', filter.status,
              AppointmentStatus.values.map((e) => DropdownMenuItem(value: e, child: Text(e.label))).toList(),
              (v) => onFilterChanged(filter.copyWith(status: v, clearStatus: v == null)))),
            SizedBox(width: w, child: _select<String>(context, 'روش نوبت', filter.bookingSource,
              bookingSources.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              (v) => onFilterChanged(filter.copyWith(bookingSource: v, clearBookingSource: v == null)))),
          ]);
        }),
        Align(alignment: AlignmentDirectional.centerEnd, child: TextButton(
          onPressed: () => onFilterChanged(const ReportAnalyticsFilter()), child: const Text('پاک‌کردن فیلترها'))),
      ])),
      const SizedBox(height: 12),
      _Chart(title: 'ترکیب روش‌های پرداخت', subtitle: 'مبالغ خالص دریافتی پس از کسر برگشت وجه', child: AppChart(
        type: AppChartType.bar, height: 210,
        points: [for (final entry in analytics.paymentsByMethod.entries) AppChartPoint(label: entry.key, value: entry.value)],
        valueFormatter: (v) => Fmt.compactMoney(v.toDouble()),
      )),
      const SizedBox(height: 12),
      _Chart(title: 'سهم دسته‌بندی خدمات', subtitle: 'توزیع درآمد خدمات بر اساس دسته ثبت‌شده', child: AppChart(
        type: AppChartType.pie, height: 148,
        points: [for (final entry in analytics.revenueByCategory.entries)
          AppChartPoint(label: entry.key, value: entry.value)],
        valueFormatter: (v) => Fmt.compactMoney(v.toDouble()),
      )),
      const SizedBox(height: 12),
      _Chart(title: 'رتبه‌بندی خدمات بر اساس درآمد', subtitle: 'رتبه‌بندی بر اساس درآمد · ${analytics.range.label}', child: AppChart(
        type: AppChartType.bar, height: 230,
        points: [for (final item in (analytics.services.toList()
          ..sort((a, b) => b.revenue.compareTo(a.revenue))).take(8))
          AppChartPoint(label: item.name, value: item.revenue)],
        valueFormatter: (v) => Fmt.compactMoney(v.toDouble()),
      )),
      const SizedBox(height: 12),
      _Chart(title: 'تعداد ارائه خدمات', subtitle: 'تعداد ارائه هر خدمت در بازه انتخاب‌شده', child: AppChart(
        type: AppChartType.bar, height: 210,
        points: [for (final service in analytics.services)
          AppChartPoint(label: service.name, value: service.count)],
        valueFormatter: (v) => FaNum.ofInt(v.round()),
      )),
      const SizedBox(height: 12),
      _Chart(title: 'روند جذب مشتری', subtitle: 'مشتریان جدید در هر بازه', child: AppChart(
        type: AppChartType.area, height: 190,
        points: [for (final e in analytics.newCustomerTrend)
          AppChartPoint(label: e.label, value: e.appointments)],
        series: [AppChartSeries(name: 'مشتری جدید', color: pal.primary,
          values: [for (final e in analytics.newCustomerTrend) e.appointments])],
        valueFormatter: (v) => FaNum.ofInt(v.round()),
      )),
      const SizedBox(height: 8),
    ]);
  }

  Widget _select<T>(BuildContext context, String label, T? value, List<DropdownMenuItem<T>> items, ValueChanged<T?> changed) {
    final pal = context.pal;
    final options = <DropdownMenuItem<T>>[
      DropdownMenuItem<T>(value: null, child: Text('همه $label')),
      ...items,
    ];
    final selectedItem = options.firstWhere(
      (item) => item.value == value,
      orElse: () => options.first,
    );

    Future<void> openOptions() async {
      final selection = await showDialog<_FilterSelection<T>>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.30),
        builder: (popupContext) {
          final maxHeight = MediaQuery.sizeOf(popupContext).height * 0.58;
          return Dialog(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            shadowColor: Colors.transparent,
            elevation: 0,
            insetPadding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 320, maxHeight: maxHeight),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: LiquidGlassLayer(
                  settings: LiquidGlassSettings.ios27Regular(
                    brightness: Theme.of(popupContext).brightness,
                    tintAmount: 0.52,
                  ),
                  defaultAppearance: LiquidGlassAppearance.ios27Regular(
                    brightness: Theme.of(popupContext).brightness,
                  ),
                  child: LiquidGlass(
                    shape: const LiquidRoundedSuperellipse(borderRadius: 22),
                    child: Container(
                      decoration: BoxDecoration(
                        color: pal.surface.withValues(alpha: 0.30),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'انتخاب $label',
                                    style: TextStyle(
                                      color: pal.textPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'بستن',
                                  onPressed: () => Navigator.of(popupContext).pop(),
                                  icon: Icon(Icons.close_rounded, size: 19, color: pal.textMuted),
                                ),
                              ],
                            ),
                          ),
                          Divider(height: 1, color: Colors.white.withValues(alpha: 0.16)),
                          Flexible(
                            child: ListView.separated(
                              shrinkWrap: true,
                              padding: const EdgeInsets.all(10),
                              itemCount: options.length,
                              separatorBuilder: (_, __) => Divider(
                                height: 1,
                                color: pal.border.withValues(alpha: 0.30),
                              ),
                              itemBuilder: (context, index) {
                                final option = options[index];
                                final selected = option.value == value;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(13),
                                  onTap: () => Navigator.of(popupContext).pop(
                                    _FilterSelection<T>(option.value),
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? pal.primaryBright.withValues(alpha: 0.13)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(13),
                                      border: selected
                                          ? Border.all(color: pal.primaryBright.withValues(alpha: 0.24))
                                          : null,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: DefaultTextStyle(
                                            style: TextStyle(
                                              color: selected ? pal.primaryBright : pal.textPrimary,
                                              fontSize: 12.5,
                                              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                            ),
                                            child: option.child,
                                          ),
                                        ),
                                        if (selected)
                                          HugeIcon(
                                            icon: HugeIcons.strokeRoundedCheckmarkCircle02,
                                            color: pal.primaryBright,
                                            size: 18,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
      if (selection != null) changed(selection.value);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: LiquidGlassLayer(
        settings: LiquidGlassSettings.ios27Regular(
          brightness: Theme.of(context).brightness,
          tintAmount: 0.34,
        ),
        child: LiquidGlass(
          shape: const LiquidRoundedSuperellipse(borderRadius: 14),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: openOptions,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                decoration: BoxDecoration(
                  color: pal.primary.withValues(alpha: 0.055),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: pal.primary.withValues(alpha: 0.22)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            style: TextStyle(color: pal.textSecondary, fontSize: 10.5),
                          ),
                          const SizedBox(height: 4),
                          DefaultTextStyle(
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: pal.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            child: selectedItem.child,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedArrowDown01,
                      color: pal.textMuted,
                      size: 17,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterSelection<T> {
  const _FilterSelection(this.value);
  final T? value;
}

class _MetricTile extends StatelessWidget {
  const _MetricTile(this.title, this.value, this.color, this.icon);
  final String title, value;
  final Color color;
  final List<List<dynamic>> icon;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: LiquidGlassLayer(
        settings: LiquidGlassSettings.ios27Regular(
          brightness: Theme.of(context).brightness,
          tintAmount: 0.22,
        ),
        child: LiquidGlass(
          shape: const LiquidRoundedSuperellipse(borderRadius: 18),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
            decoration: BoxDecoration(
              color: pal.surface.withValues(alpha: 0.24),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: pal.primary.withValues(alpha: 0.14)),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: HugeIcon(icon: icon, color: color, size: 25),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: pal.textSecondary)),
                      const SizedBox(height: 4),
                      Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: pal.textPrimary)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Chart extends StatelessWidget {
  const _Chart({required this.title, required this.subtitle, required this.child});
  final String title, subtitle; final Widget child;
  @override Widget build(BuildContext context) => AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: context.pal.textPrimary)),
    const SizedBox(height: 3), Text(subtitle, style: TextStyle(fontSize: 10, color: context.pal.textMuted)),
    const SizedBox(height: 10), child,
  ]));
}
