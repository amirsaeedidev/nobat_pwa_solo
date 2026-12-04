import 'package:flutter/material.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/widgets/app_chart.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../data/models/dashboard_stats.dart';

/// Compatibility adapter; rendering is delegated to the shared chart layer.
class RevenueBarChart extends StatelessWidget {
  const RevenueBarChart({super.key, required this.data, this.height = 190, this.onPointTap, this.axisLabels});
  final List<RevenuePoint> data;
  final double height;
  final ValueChanged<int>? onPointTap;
  final List<String>? axisLabels;

  @override
  Widget build(BuildContext context) => AppChart(
    type: AppChartType.bar,
    height: height,
    points: [for (var i = 0; i < data.length; i++) AppChartPoint(label: data[i].label, displayLabel: axisLabels != null && i < axisLabels!.length ? axisLabels![i] : null, value: data[i].value)],
    valueFormatter: (value) => Fmt.compactMoney(value.toDouble()),
    showLegend: false,
    onPointTap: (label, series, value) {
      final index = data.indexWhere((item) => item.label == label);
      if (index >= 0) onPointTap?.call(index);
    },
  );
}

/// Line chart with optional second repository-backed series for comparisons.
class RevenueLineChart extends StatelessWidget {
  const RevenueLineChart({super.key, required this.data, this.height = 180, this.showSecondary = false, this.onPointTap, this.axisLabels});
  final List<RevenuePoint> data;
  final double height;
  final bool showSecondary;
  final ValueChanged<int>? onPointTap;
  final List<String>? axisLabels;

  @override
  Widget build(BuildContext context) {
    final palette = context.pal;
    return AppChart(
      type: AppChartType.line,
      height: height,
      points: [for (var i = 0; i < data.length; i++) AppChartPoint(label: data[i].label, displayLabel: axisLabels != null && i < axisLabels!.length ? axisLabels![i] : null, value: data[i].value)],
      series: [
        AppChartSeries(name: 'درآمد', color: palette.primary,
          values: [for (final item in data) item.value]),
        if (showSecondary)
          AppChartSeries(name: 'هزینه', color: palette.warning,
            values: [for (final item in data) item.secondary]),
      ],
      valueFormatter: (value) => Fmt.compactMoney(value.toDouble()),
      onPointTap: (label, series, value) {
        final index = data.indexWhere((item) => item.label == label);
        if (index >= 0) onPointTap?.call(index);
      },
    );
  }
}

/// Status donut uses the same semantic status colors in every app theme.
class StatusDonut extends StatelessWidget {
  const StatusDonut({super.key, required this.counts, this.size = 150, this.centerLabel = 'نوبت', this.onSegmentTap});
  final Map<String, int> counts;
  final double size;
  final String centerLabel;
  final ValueChanged<String>? onSegmentTap;

  Color _statusColor(String label, AppPalette palette) {
    if (label.contains('انتظار')) return const Color(0xFFF59E0B);
    if (label.contains('عدم حضور') || label.contains('مراجعه') || label.contains('غیبت')) return const Color(0xFF9CA3AF);
    if (label.contains('لغو') || label.contains('رد')) return const Color(0xFFEF4444);
    if (label.contains('تأیید') || label.contains('تایید')) return const Color(0xFF2563EB);
    if (label.contains('تکمیل') || label.contains('انجام')) return const Color(0xFF22C55E);
    return palette.primaryBright;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.pal;
    // A fixed width keeps the chart renderer away from unbounded Row
    // constraints; otherwise it would fall back to the screen width and
    // overflow its siblings.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          child: AppChart(
        type: AppChartType.donut,
        height: size,
        centerLabel: centerLabel,
        points: [
          for (final entry in counts.entries)
            AppChartPoint(label: entry.key, value: entry.value, color: _statusColor(entry.key, palette)),
        ],
        showLegend: false,
            onPointTap: (label, series, value) => onSegmentTap?.call(label),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 6,
          children: [
            for (final entry in counts.entries)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: _statusColor(entry.key, palette),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    entry.key,
                    style: TextStyle(fontSize: 9, color: palette.textSecondary),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    entry.value.toString(),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: palette.textPrimary),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// Shared entrance animation retained for existing report layouts.
class ReportChartEntrance extends StatelessWidget {
  const ReportChartEntrance({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 520),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(offset: Offset(0, (1 - value) * 18), child: child),
    ),
  );
}
