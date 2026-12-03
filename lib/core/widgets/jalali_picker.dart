import 'package:flutter/material.dart';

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
    // از همان محاسبه ۴۲ خانه‌ای تقویم اصلی استفاده می‌شود.
    final cells = jalaliMonthGrid(_visible);
    final previousMonth = _visible.addMonths(-1);
    final nextMonth = _visible.addMonths(1);
    final canGoPrevious = widget.minDate == null ||
        JalaliDate(previousMonth.year, previousMonth.month, previousMonth.monthLength)
            .compareTo(widget.minDate!) >= 0;
    final canGoNext = widget.maxDate == null ||
        JalaliDate(nextMonth.year, nextMonth.month, 1).compareTo(widget.maxDate!) <= 0;
    final today = JalaliDate.today();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: canGoPrevious ? () => setState(() => _visible = previousMonth) : null,
              icon: Directionality(textDirection: TextDirection.ltr, child: Icon(Icons.chevron_right_rounded, color: canGoPrevious ? pal.textSecondary : pal.textMuted)),
            ),
            Expanded(
              child: Text(
                '${_visible.monthName} ${FaNum.ofInt(_visible.year)}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: pal.textPrimary),
              ),
            ),
            IconButton(
              onPressed: canGoNext ? () => setState(() => _visible = nextMonth) : null,
              icon: Directionality(textDirection: TextDirection.ltr, child: Icon(Icons.chevron_left_rounded, color: canGoNext ? pal.textSecondary : pal.textMuted)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final name in JalaliDate.weekdayShortNames)
              Expanded(
                child: Center(
                  child: Text(name, style: TextStyle(fontSize: 11, color: pal.textMuted)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 42,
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
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? pal.primary : (isToday ? pal.surfaceAlt : (isCurrentMonth ? pal.surfaceAlt : Colors.transparent)),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: isSelected ? pal.primary : (isToday ? pal.primary.withValues(alpha: 0.5) : (isCurrentMonth ? pal.border : Colors.transparent)),
                  ),
                ),
                child: Text(
                  FaNum.ofInt(date.day),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: !enabled
                        ? pal.textMuted.withValues(alpha: 0.4)
                        : (isSelected ? Colors.white : (isCurrentMonth ? pal.textPrimary : pal.textMuted.withValues(alpha: 0.55))),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: FilledButton(
            onPressed: _enabled(_selected) ? () => Navigator.of(context).pop(_selected) : null,
            child: Text('تأیید ${_selected.long}'),
          ),
        ),
      ],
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
