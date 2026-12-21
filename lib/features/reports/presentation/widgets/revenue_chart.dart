import 'package:flutter/material.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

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
  const StatusDonut({super.key, required this.counts, this.size = 150, this.centerLabel = 'نوبت', this.onSegmentTap, this.useGlassLegend = false});
  final Map<String, int> counts;
  final double size;
  final String centerLabel;
  final ValueChanged<String>? onSegmentTap;
  final bool useGlassLegend;

  static const Color _glassTurquoise = Color(0xFF32B8C8);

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
    final legend = Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 8,
      children: [
        for (final entry in counts.entries)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _statusColor(entry.key, palette),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(entry.key, style: TextStyle(fontSize: 10, color: palette.textSecondary)),
              const SizedBox(width: 4),
              Text(entry.value.toString(),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: palette.textPrimary)),
            ],
          ),
      ],
    );

    final chart = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1050),
      curve: Curves.easeOutCubic,
      builder: (context, progress, child) => Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, (1 - progress) * 22),
          child: child,
        ),
      ),
      child: SizedBox(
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
    );

    if (!useGlassLegend) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [chart, const SizedBox(height: 8), legend],
      );
    }

    // The donut stays a true circular chart. The translucent turquoise glass
    // panel sits in front of its lower edge, like the supplied visual reference.
    // Its legend content rises gently from below the panel and is clipped to
    // the glass surface so the motion feels like a soft sunrise.
    final legendSignature = counts.entries.map((entry) => '${entry.key}:${entry.value}').join('|');
    return SizedBox(
      width: double.infinity,
      height: size + 90,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(child: chart),
          ),
          Positioned(
            top: size - 12,
            left: 0,
            right: 0,
            child: LiquidGlassLayer(
              settings: LiquidGlassSettings.ios27Regular(
                brightness: Theme.of(context).brightness,
                tintAmount: 0.24,
              ),
              child: LiquidGlass(
                shape: const LiquidRoundedSuperellipse(borderRadius: 16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    color: _glassTurquoise.withValues(alpha: 0.105),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _glassTurquoise.withValues(alpha: 0.48),
                      width: 1.15,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _glassTurquoise.withValues(alpha: 0.10),
                        blurRadius: 18,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(legendSignature),
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 1250),
                      curve: Curves.easeOutQuart,
                      child: legend,
                      builder: (context, progress, child) => Opacity(
                        opacity: progress,
                        child: Transform.translate(
                          offset: Offset(0, (1 - progress) * 28),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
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
