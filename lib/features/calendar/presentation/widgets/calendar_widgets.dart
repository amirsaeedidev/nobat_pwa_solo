import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../data/models/appointment.dart';
import '../../../../data/models/enums.dart';
import '../providers/calendar_provider.dart';

/// جدول ماه شمسی با تعداد نوبت هر روز.
class JalaliMonthGrid extends StatelessWidget {
  const JalaliMonthGrid({
    super.key,
    required this.provider,
    required this.onSelect,
    this.compact = false,
  });

  final CalendarProvider provider;
  final ValueChanged<JalaliDate> onSelect;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final cells = provider.monthGrid(provider.anchor);
    final today = JalaliDate.today();
    final brightness = Theme.of(context).brightness;

    return LiquidGlassLayer(
      settings: LiquidGlassSettings.ios27Regular(
        brightness: brightness,
        tintAmount: 0.14,
      ),
      defaultAppearance: LiquidGlassAppearance.ios27Regular(brightness: brightness),
      child: Column(
        children: [
          LiquidGlass(
            shape: const LiquidRoundedSuperellipse(borderRadius: 14),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    pal.surfaceAlt.withValues(alpha: 0.58),
                    pal.surface.withValues(alpha: 0.34),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: pal.border.withValues(alpha: 0.72)),
              ),
              child: Row(
                children: [
                  for (var index = 0; index < JalaliDate.weekdayShortNames.length; index++)
                    Expanded(
                      child: Center(
                        child: today.weekday == index
                            ? LiquidGlass(
                                shape: const LiquidRoundedSuperellipse(borderRadius: 18),
                                child: Container(
                                  width: 30,
                                  height: 30,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: pal.primary.withValues(alpha: 0.16),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: pal.primary.withValues(alpha: 0.48),
                                      width: 0.9,
                                    ),
                                  ),
                                  child: Text(
                                    JalaliDate.weekdayShortNames[index],
                                    style: TextStyle(
                                      fontSize: compact ? 10 : 11,
                                      color: pal.primaryBright,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              )
                            : SizedBox(
                                width: 30,
                                height: 30,
                                child: Center(
                                  child: Text(
                                    JalaliDate.weekdayShortNames[index],
                                    style: TextStyle(
                                      fontSize: compact ? 10 : 11,
                                      color: pal.textPrimary,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 9),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cells.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: compact ? 1 : 3,
              crossAxisSpacing: compact ? 5 : 7,
              childAspectRatio: compact ? 1.05 : 0.92,
            ),
            itemBuilder: (context, index) {
              final cell = cells[index];
              final appointments = provider.appointmentsOn(cell.date)
                  .where((a) => a.status != AppointmentStatus.cancelled)
                  .toList();
              final isSelected = cell.date.sameDay(provider.selected);
              final isToday = cell.date.sameDay(today);
              final isHoliday = provider.isHoliday(cell.date);
              return GestureDetector(
                onTap: () => onSelect(cell.date),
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
                              ? pal.primary.withValues(alpha: 0.13)
                              : (cell.isCurrentMonth
                                  ? pal.surfaceAlt.withValues(alpha: 0.42)
                                  : Colors.transparent)),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: isSelected
                            ? Colors.white.withValues(alpha: 0.5)
                            : (isToday
                                ? pal.primary.withValues(alpha: 0.68)
                                : Colors.white.withValues(alpha: 0.22)),
                        width: isSelected || isToday ? 1.35 : 0.8,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          FaNum.ofInt(cell.date.day),
                          style: TextStyle(
                            fontSize: compact ? 10.5 : 12,
                            fontWeight: isSelected || isToday ? FontWeight.w900 : FontWeight.w600,
                            color: isSelected
                                ? Colors.white
                                : (isHoliday
                                    ? pal.danger.withValues(alpha: 0.95)
                                    : (cell.isCurrentMonth
                                        ? pal.textPrimary
                                        : pal.textMuted.withValues(alpha: 0.42))),
                          ),
                        ),
                        if (appointments.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final appointment in appointments.take(3))
                                Container(
                                  width: 6,
                                  height: 6,
                                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                  decoration: BoxDecoration(
                                    color: isSelected ? Colors.white : appointment.status.color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                        ] else if (isToday && !isSelected) ...[
                          const SizedBox(height: 3),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(color: pal.primaryBright, shape: BoxShape.circle),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 7),
          Transform.translate(
            offset: const Offset(0, -40),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  _LegendDot(color: AppointmentStatus.confirmed.color, label: 'تأیید شده'),
                  const SizedBox(width: 14),
                  _LegendDot(color: AppointmentStatus.pending.color, label: 'در انتظار'),
                  const SizedBox(width: 14),
                  _LegendDot(color: AppointmentStatus.completed.color, label: 'تکمیل شده'),
                  const SizedBox(width: 14),
                  _LegendDot(color: AppointmentStatus.cancelled.color, label: 'تعطیل'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.30), blurRadius: 5)],
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: context.pal.textSecondary),
        ),
      ],
    );
  }
}

/// کارت روز با نشان تاریخ و نوبت‌ها (بازسازی تصویر مرجع تقویم).
class CalendarDayCard extends StatelessWidget {
  const CalendarDayCard({
    super.key,
    required this.date,
    required this.appointments,
    this.onAdd,
    this.onBroadcast,
    this.onTapAppointment,
  });

  final JalaliDate date;
  final List<Appointment> appointments;
  final VoidCallback? onAdd;
  final VoidCallback? onBroadcast;
  final ValueChanged<Appointment>? onTapAppointment;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final active = appointments.where((a) => a.status.isActive).length;
    final isToday = date.sameDay(JalaliDate.today());

    final dayCard = AppCard(
      color: Colors.transparent,
      radius: AppRadius.xl,
      padding: const EdgeInsets.all(12),
      borderColor: Colors.white.withValues(alpha: 0.24),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DateBadge(date: date, highlighted: isToday),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      date.weekdayName,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: pal.textPrimary),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${FaNum.ofInt(active)} نوبت فعال',
                      style: TextStyle(fontSize: 11, color: pal.textMuted),
                    ),
                    if (isToday)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: StatusBadge(label: 'امروز', color: pal.primaryBright, dense: true),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MiniActionButton(
                    label: 'نوبت جدید',
                    icon: HugeIcons.strokeRoundedAdd01,
                    color: pal.primary,
                    onTap: onAdd,
                  ),
                  const SizedBox(height: 6),
                  _MiniActionButton(
                    label: 'پیام همگانی',
                    icon: HugeIcons.strokeRoundedMessage01,
                    color: pal.purple,
                    onTap: onBroadcast,
                  ),
                ],
              ),
            ],
          ),
          if (appointments.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final appointment in appointments) ...[
              _AppointmentRow(
                appointment: appointment,
                onTap: () => onTapAppointment?.call(appointment),
              ),
              if (appointment != appointments.last) const SizedBox(height: 7),
            ],
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'نوبتی برای این روز ثبت نشده است',
                style: TextStyle(fontSize: 11, color: pal.textMuted),
              ),
            ),
        ],
      ),
    );

    return LiquidGlassLayer(
      settings: LiquidGlassSettings.ios27Regular(brightness: Theme.of(context).brightness, tintAmount: 0.10),
      defaultAppearance: LiquidGlassAppearance.ios27Regular(brightness: Theme.of(context).brightness),
      child: LiquidGlass(shape: const LiquidRoundedSuperellipse(borderRadius: AppRadius.xl), child: dayCard),
    );
  }
}

class _DateBadge extends StatelessWidget {
  const _DateBadge({required this.date, required this.highlighted});

  final JalaliDate date;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      width: 62,
      height: 62,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: highlighted
              ? [pal.primary, pal.primaryBright]
              : [pal.info.withValues(alpha: 0.9), pal.primary.withValues(alpha: 0.7)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(17),
        boxShadow: AppShadows.glow(pal.primary, opacity: 0.22, blur: 16),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            FaNum.ofInt(date.day),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white, height: 1.1),
          ),
          Text(
            date.monthName,
            style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.9), height: 1.3),
          ),
        ],
      ),
    );
  }
}

class _MiniActionButton extends StatelessWidget {
  const _MiniActionButton({required this.label, required this.icon, required this.color, this.onTap});

  final String label;
  final List<List<dynamic>> icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HugeIcon(icon: icon, size: 13, color: Colors.white),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppointmentRow extends StatelessWidget {
  const _AppointmentRow({required this.appointment, this.onTap});

  final Appointment appointment;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: LiquidGlass(
        shape: const LiquidRoundedSuperellipse(borderRadius: AppRadius.md),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: pal.surface.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.22 : 0.48),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
          ),
          child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    appointment.customerName,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pal.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      LiquidGlass(
                        shape: const LiquidRoundedSuperellipse(borderRadius: 20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: appointment.status.color.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.20 : 0.13),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: appointment.status.color.withValues(alpha: 0.48), width: 1),
                            boxShadow: [BoxShadow(color: appointment.status.color.withValues(alpha: 0.10), blurRadius: 6)],
                          ),
                          child: Text(
                            appointment.status.label,
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: appointment.status.color),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        appointment.serviceName,
                        style: TextStyle(fontSize: 10, color: pal.textMuted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              Fmt.time(appointment.startAt.hour, appointment.startAt.minute),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: pal.textPrimary),
            ),
            const SizedBox(width: 8),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: pal.success.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: pal.success.withValues(alpha: 0.3)),
              ),
              child: HugeIcon(icon: HugeIcons.strokeRoundedClock01, size: 15, color: pal.success),
            ),
          ],
        ),
      ),
    ),
  );
  }
}

/// نوار انتخاب ماه با دکمه‌های ناوبری.
class CalendarHeader extends StatelessWidget {
  const CalendarHeader({
    super.key,
    required this.title,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
    required this.onRefresh,
    this.trailing,
  });

  final String title;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;
  final VoidCallback onRefresh;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Row(
      children: [
        HugeIconCircleButton(icon: HugeIcons.strokeRoundedArrowRight01, size: 34, iconSize: 17, tooltip: 'ماه قبل', onTap: onPrevious),
        const SizedBox(width: 6),
        Expanded(
          child: Center(
            child: Text(
              title,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: pal.textPrimary),
            ),
          ),
        ),
        const SizedBox(width: 6),
        HugeIconCircleButton(icon: HugeIcons.strokeRoundedArrowLeft01, size: 34, iconSize: 17, tooltip: 'ماه بعد', onTap: onNext),
        const SizedBox(width: 8),
        SoftButton(label: 'امروز', hugeIcon: HugeIcons.strokeRoundedCalendar03, dense: true, onTap: onToday),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'بازآوری تقویم',
          onPressed: onRefresh,
          padding: const EdgeInsets.all(8),
          constraints: const BoxConstraints(minWidth: 46, minHeight: 46),
          splashRadius: 23,
          icon: HugeIcon(icon: HugeIcons.strokeRoundedRefresh, size: 27, color: pal.textPrimary),
        ),
      ],
    );
  }
}

/// ستون زمانی نمای روزانه.
class DayTimeline extends StatelessWidget {
  const DayTimeline({
    super.key,
    required this.slots,
    required this.onSlotTap,
    this.hourHeight = 62,
  });

  final List<TimeSlot> slots;
  final void Function(TimeSlot slot) onSlotTap;
  final double hourHeight;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final visible = slots.where((s) => s.isBooked).toList();
    if (visible.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(child: Text('نوبتی نیست', style: TextStyle(fontSize: 12, color: pal.textMuted, fontWeight: FontWeight.w600))),
      );
    }
    return Column(
      children: [
        for (final slot in visible)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 46,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      FaNum.convert(slot.label),
                      style: TextStyle(fontSize: 10.5, color: pal.textMuted, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => onSlotTap(slot),
                    child: LiquidGlass(
                      shape: const LiquidRoundedSuperellipse(borderRadius: 12),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        constraints: BoxConstraints(minHeight: hourHeight * 0.78),
                        decoration: BoxDecoration(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(
                            color: slot.isBooked
                                ? slot.appointment!.status.color.withValues(alpha: 0.55)
                                : Colors.white.withValues(alpha: 0.24),
                          ),
                        ),
                        child: slot.isBooked
                          ? Row(
                              children: [
                                Container(
                                  width: 4,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: slot.appointment!.status.color,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        slot.appointment!.customerName,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: pal.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        '${slot.appointment!.serviceName}',
                                        style: TextStyle(fontSize: 10, color: pal.textMuted),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                StatusBadge(
                                  label: slot.appointment!.status.label,
                                  color: slot.appointment!.status.color,
                                  dense: true,
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                HugeIcon(icon: HugeIcons.strokeRoundedAdd01, size: 14, color: pal.textMuted),
                                const SizedBox(width: 6),
                                Text(
                                  slot.isPast ? 'زمان گذشته' : 'آزاد — ثبت نوبت',
                                  style: TextStyle(fontSize: 10.5, color: pal.textMuted),
                                ),
                              ],
                            ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// دکمه‌های ناوبری سریع به صفحه رزرو.
class PublicBookingHint extends StatelessWidget {
  const PublicBookingHint({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return AppCard(
      color: pal.primary.withValues(alpha: 0.08),
      borderColor: pal.primary.withValues(alpha: 0.3),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: pal.primaryBright.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: pal.primaryBright.withValues(alpha: 0.24)),
            ),
            alignment: Alignment.center,
            child: HugeIcon(icon: HugeIcons.strokeRoundedGlobe, color: pal.primaryBright, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('لینک رزرو اختصاصی شما',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: pal.textPrimary)),
                Text('datetime.app/book/datetime-salon',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(fontSize: 10, color: pal.textMuted)),
              ],
            ),
          ),
          SoftButton(label: 'مشاهده', dense: true, onTap: () => context.push('/book')),
        ],
      ),
    );
  }
}
