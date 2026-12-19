import 'package:flutter/material.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import '../../app/theme/app_palette.dart';
import '../../app/theme/app_tokens.dart';
import '../utils/fa_num.dart';
import '../utils/formatters.dart';
import '../utils/jalali.dart';
import 'feedback.dart';

/// انتخابگر تاریخ شمسی (بدون هیچ نمایش تاریخ میلادی).
Future<JalaliDate?> showJalaliDatePicker(
  BuildContext context, {
  JalaliDate? initial,
  JalaliDate? minDate,
  JalaliDate? maxDate,
  String title = 'انتخاب تاریخ',
}) {
  return showAppSheet<JalaliDate>(
    context,
    title: title,
    useRootNavigator: true,
    bottomOffset: MediaQuery.sizeOf(context).width < 900 ? 112 : 0,
    child: _JalaliPickerBody(initial: initial, minDate: minDate, maxDate: maxDate),
  );
}

class _JalaliPickerBody extends StatefulWidget {
  const _JalaliPickerBody({this.initial, this.minDate, this.maxDate});

  final JalaliDate? initial;
  final JalaliDate? minDate;
  final JalaliDate? maxDate;

  @override
  State<_JalaliPickerBody> createState() => _JalaliPickerBodyState();
}

class _JalaliPickerBodyState extends State<_JalaliPickerBody> {
  late JalaliDate _visible;
  late JalaliDate _selected;

  @override
  void initState() {
    super.initState();
    _selected = _clamp(widget.initial ?? JalaliDate.today());
    _visible = _selected;
  }

  JalaliDate _clamp(JalaliDate date) {
    if (widget.minDate != null && date.isBefore(widget.minDate!)) return widget.minDate!;
    if (widget.maxDate != null && date.isAfter(widget.maxDate!)) return widget.maxDate!;
    return date;
  }

  bool _enabled(JalaliDate date) {
    if (widget.minDate != null && date.isBefore(widget.minDate!)) return false;
    if (widget.maxDate != null && date.isAfter(widget.maxDate!)) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final first = JalaliDate(_visible.year, _visible.month, 1);
    final cells = jalaliMonthGrid(_visible);
    final previousMonth = _visible.addMonths(-1);
    final nextMonth = _visible.addMonths(1);
    final canGoPrevious = widget.minDate == null ||
        JalaliDate(previousMonth.year, previousMonth.month, previousMonth.monthLength)
            .compareTo(widget.minDate!) >= 0;
    final canGoNext = widget.maxDate == null ||
        JalaliDate(nextMonth.year, nextMonth.month, 1).compareTo(widget.maxDate!) <= 0;
    final today = JalaliDate.today();
    final brightness = Theme.of(context).brightness;

    return LiquidGlassLayer(
      settings: LiquidGlassSettings.ios27Regular(
        brightness: brightness,
        tintAmount: 0.52,
      ),
      defaultAppearance: LiquidGlassAppearance.ios27Regular(brightness: brightness),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiquidGlass(
            shape: const LiquidRoundedSuperellipse(borderRadius: 22),
            shadows: [
              BoxShadow(
                color: pal.primary.withValues(alpha: 0.14),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    pal.primary.withValues(alpha: 0.16),
                    pal.purple.withValues(alpha: 0.08),
                    Colors.white.withValues(alpha: 0.08),
                  ],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.white.withValues(alpha: 0.34)),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'ماه قبل',
                    onPressed: canGoPrevious ? () => setState(() => _visible = previousMonth) : null,
                    icon: Icon(Icons.chevron_left_rounded, color: canGoPrevious ? pal.textSecondary : pal.textMuted),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '${_visible.monthName} ${FaNum.ofInt(_visible.year)}',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: pal.textPrimary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'تقویم شمسی',
                          style: TextStyle(fontSize: 9.5, color: pal.textMuted, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'ماه بعد',
                    onPressed: canGoNext ? () => setState(() => _visible = nextMonth) : null,
                    icon: Icon(Icons.chevron_right_rounded, color: canGoNext ? pal.textSecondary : pal.textMuted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final name in JalaliDate.weekdayShortNames)
                Expanded(
                  child: Center(
                    child: Text(
                      name,
                      style: TextStyle(fontSize: 10.5, color: pal.textMuted, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 9),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cells.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 7,
              crossAxisSpacing: 7,
              childAspectRatio: 0.92,
            ),
            itemBuilder: (context, index) {
              final date = cells[index];
              final isCurrentMonth = date.year == first.year && date.month == first.month;
              final isSelected = date.sameDay(_selected);
              final isToday = date.sameDay(today);
              final enabled = _enabled(date);
              return GestureDetector(
                onTap: enabled
                    ? () => setState(() {
                          _selected = date;
                          if (!isCurrentMonth) _visible = date;
                        })
                    : null,
                child: LiquidGlass(
                  shape: const LiquidRoundedSuperellipse(borderRadius: 13),
                  shadows: isSelected
                      ? [
                          BoxShadow(
                            color: pal.primary.withValues(alpha: 0.28),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : const [],
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 190),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: isSelected
                          ? LinearGradient(
                              colors: [pal.primary, pal.primaryBright],
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                            )
                          : null,
                      color: isSelected
                          ? null
                          : (isToday
                              ? pal.primary.withValues(alpha: 0.14)
                              : (isCurrentMonth
                                  ? pal.surfaceAlt.withValues(alpha: 0.46)
                                  : pal.surfaceAlt.withValues(alpha: 0.12))),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: isSelected
                            ? Colors.white.withValues(alpha: 0.52)
                            : (isToday ? pal.primary.withValues(alpha: 0.72) : Colors.white.withValues(alpha: 0.24)),
                        width: isSelected || isToday ? 1.35 : 0.9,
                      ),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Text(
                          FaNum.ofInt(date.day),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected || isToday ? FontWeight.w900 : FontWeight.w600,
                            color: !enabled
                                ? pal.textMuted.withValues(alpha: 0.35)
                                : (isSelected
                                    ? Colors.white
                                    : (isCurrentMonth ? pal.textPrimary : pal.textMuted.withValues(alpha: 0.48))),
                          ),
                        ),
                        if (isToday && !isSelected)
                          Positioned(
                            bottom: 4,
                            child: Container(
                              width: 4,
                              height: 4,
                              decoration: BoxDecoration(color: pal.primaryBright, shape: BoxShape.circle),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _selected = _clamp(today);
                    _visible = _selected;
                  }),
                  icon: const Icon(Icons.today_rounded, size: 17),
                  label: const Text('امروز'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: pal.primaryBright,
                    side: BorderSide(color: pal.primary.withValues(alpha: 0.36)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _enabled(_selected) ? () => Navigator.of(context).pop(_selected) : null,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text('تأیید ${_selected.long}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: pal.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// انتخاب ساعت از خانه‌های زمانی موجود.
Future<TimeOfDayLite?> showTimePickerSheet(
  BuildContext context, {
  TimeOfDayLite? initial,
  List<TimeOfDayLite>? slots,
  List<TimeOfDayLite> unavailableSlots = const [],
  String title = 'انتخاب ساعت',
}) {
  final options = slots ??
      [
        for (var hour = 8; hour < 21; hour++)
          for (var minute in const [0, 15, 30, 45]) TimeOfDayLite(hour, minute),
      ];
  final unavailable = unavailableSlots.map((slot) => slot.hour.toString() + ':' + slot.minute.toString()).toSet();
  return showAppSheet<TimeOfDayLite>(
    context,
    title: title,
    useRootNavigator: true,
    bottomOffset: MediaQuery.sizeOf(context).width < 900 ? 112 : 0,
    child: Builder(
      builder: (sheetContext) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final slot in options)
            Builder(builder: (slotContext) {
              final key = slot.hour.toString() + ':' + slot.minute.toString();
              final isBusy = unavailable.contains(key);
              final isSelected = initial != null && initial.hour == slot.hour && initial.minute == slot.minute;
              final pal = slotContext.pal;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: isBusy ? null : () => Navigator.of(sheetContext, rootNavigator: true).pop(slot),
                child: Container(
                  width: 78,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isBusy ? pal.danger.withValues(alpha: 0.88) : (isSelected ? pal.primary : pal.surfaceAlt),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: isBusy ? pal.danger : (isSelected ? pal.primaryBright : pal.border)),
                    boxShadow: isSelected && !isBusy
                        ? [BoxShadow(color: pal.primary.withValues(alpha: 0.22), blurRadius: 10)]
                        : const [],
                  ),
                  child: Text(
                    Fmt.time(slot.hour, slot.minute),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isBusy || isSelected ? Colors.white : pal.textPrimary,
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    ),
  );
}

/// ساختار سبک برای ساعت.
class TimeOfDayLite {
  const TimeOfDayLite(this.hour, this.minute);

  final int hour;
  final int minute;

  factory TimeOfDayLite.fromDate(DateTime date) => TimeOfDayLite(date.hour, date.minute);
}
