import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/widgets/app_chart.dart';
import '../../../../core/utils/fa_num.dart';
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
  const StatusDonut({
    super.key,
    required this.counts,
    this.size = 150,
    this.centerLabel = 'نوبت',
    this.onSegmentTap,
    this.useGlassLegend = false,
  });

  final Map<String, int> counts;
  final double size;
  final String centerLabel;
  final ValueChanged<String>? onSegmentTap;

  /// Kept for compatibility with existing callers; the legend is now unboxed.
  final bool useGlassLegend;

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
    final entries = counts.entries.where((entry) => entry.value > 0).toList();
    final total = entries.fold<int>(0, (sum, entry) => sum + entry.value);

    final legend = Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 10,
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
              Text(
                entry.value.toString(),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: palette.textPrimary),
              ),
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
          offset: Offset(0, (1 - progress) * 16),
          child: child,
        ),
      ),
      child: _StatusDonutChart(
        size: size,
        entries: entries,
        total: total,
        centerLabel: centerLabel,
        centerValueColor: palette.textPrimary,
        centerLabelColor: palette.textMuted,
        onSegmentTap: onSegmentTap,
        colorFor: (label) => _statusColor(label, palette),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        chart,
        const SizedBox(height: 14),
        TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          child: legend,
          builder: (context, progress, child) => Opacity(
            opacity: progress,
            child: Transform.translate(
              offset: Offset(0, (1 - progress) * 8),
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusDonutChart extends StatelessWidget {
  const _StatusDonutChart({
    required this.size,
    required this.entries,
    required this.total,
    required this.centerLabel,
    required this.centerValueColor,
    required this.centerLabelColor,
    required this.onSegmentTap,
    required this.colorFor,
  });

  final double size;
  final List<MapEntry<String, int>> entries;
  final int total;
  final String centerLabel;
  final Color centerValueColor;
  final Color centerLabelColor;
  final ValueChanged<String>? onSegmentTap;
  final Color Function(String label) colorFor;

  void _handleTap(TapUpDetails details) {
    if (onSegmentTap == null || total <= 0) return;
    final center = Offset(size / 2, size / 2);
    final delta = details.localPosition - center;
    final radius = delta.distance;
    final ringCenterRadius = size * 0.43 - size * 0.15 / 2;
    if ((radius - ringCenterRadius).abs() > size * 0.15 / 2 + 5) return;

    var angle = math.atan2(delta.dy, delta.dx) + math.pi / 2;
    angle = (angle % (2 * math.pi) + 2 * math.pi) % (2 * math.pi);
    var accumulated = 0.0;
    for (final entry in entries) {
      final sweep = 2 * math.pi * entry.value / total;
      if (angle >= accumulated && angle < accumulated + sweep) {
        onSegmentTap?.call(entry.key);
        return;
      }
      accumulated += sweep;
    }
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 850),
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => SizedBox(
        width: size,
        height: size,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: onSegmentTap == null ? null : _handleTap,
          child: CustomPaint(
            painter: _StatusDonutPainter(
              entries: entries,
              total: total,
              progress: progress,
              colorFor: colorFor,
              brightness: Theme.of(context).brightness,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    FaNum.ofInt(total),
                    style: TextStyle(
                      color: centerValueColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    centerLabel,
                    style: TextStyle(color: centerLabelColor, fontSize: 10),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusDonutPainter extends CustomPainter {
  const _StatusDonutPainter({
    required this.entries,
    required this.total,
    required this.progress,
    required this.colorFor,
    required this.brightness,
  });

  final List<MapEntry<String, int>> entries;
  final int total;
  final double progress;
  final Color Function(String label) colorFor;
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    final dimension = math.min(size.width, size.height).toDouble();
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = dimension * 0.43;
    final strokeWidth = dimension * 0.15;
    final arcRadius = outerRadius - strokeWidth / 2;
    final arcRect = Rect.fromCircle(center: center, radius: arcRadius);
    final gradientRect = Rect.fromCircle(center: center, radius: outerRadius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = (brightness == Brightness.dark ? Colors.white : Colors.black)
          .withValues(alpha: brightness == Brightness.dark ? 0.12 : 0.07);
    canvas.drawArc(arcRect, -math.pi / 2, 2 * math.pi, false, trackPaint);

    if (total <= 0 || entries.isEmpty) return;

    var startAngle = -math.pi / 2;
    for (final entry in entries) {
      final sectionSweep = 2 * math.pi * entry.value / total;
      final visibleSweep = sectionSweep * progress;
      if (visibleSweep <= 0) {
        startAngle += sectionSweep;
        continue;
      }

      final gap = math.min(0.055, visibleSweep * 0.12).toDouble();
      final drawStart = startAngle + gap / 2;
      final drawSweep = math.max(0.0, visibleSweep - gap).toDouble();
      final color = colorFor(entry.key);

      final glowPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 5
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.17 * progress)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawArc(arcRect, drawStart, drawSweep, false, glowPaint);

      final fillPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..shader = RadialGradient(
          radius: 1.0,
          colors: [
            color.withValues(alpha: 0.12),
            color.withValues(alpha: 0.48),
            Color.lerp(color, Colors.white, 0.12)!.withValues(alpha: 0.98),
          ],
          stops: const [0, 0.64, 1],
        ).createShader(gradientRect);
      canvas.drawArc(arcRect, drawStart, drawSweep, false, fillPaint);

      final glossPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.23 * progress);
      canvas.drawArc(arcRect, drawStart, drawSweep, false, glossPaint);

      startAngle += sectionSweep;
    }
  }

  bool _sameEntries(List<MapEntry<String, int>> a, List<MapEntry<String, int>> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index].key != b[index].key || a[index].value != b[index].value) {
        return false;
      }
    }
    return true;
  }

  @override
  bool shouldRepaint(covariant _StatusDonutPainter oldDelegate) =>
      !_sameEntries(oldDelegate.entries, entries) ||
      oldDelegate.total != total ||
      oldDelegate.progress != progress ||
      oldDelegate.brightness != brightness;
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
