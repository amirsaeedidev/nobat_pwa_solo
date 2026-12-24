import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/models/enums.dart';
import '../../../appointments/presentation/widgets/appointment_tile.dart';
import '../providers/calendar_provider.dart';
import '../widgets/calendar_widgets.dart';

/// تقویم شمسی نوبت‌ها با نمای روزانه، هفتگی و ماهانه.
class CalendarPage extends StatelessWidget {
  const CalendarPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<CalendarProvider>();
    // Calendar page listens to the selected date, view, appointments and service filters.
    context.select<CalendarProvider, Object?>((p) => (
      p.view, p.anchor, p.selected, p.services, p.serviceId,
      p.loading, p.appointments, p.isHoliday(JalaliDate.today()),
    ));
    final pal = context.pal;
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;

    final controls = _CalendarGlassPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CalendarHeader(
            title: switch (provider.view) {
              CalendarView.monthly => '${provider.anchor.monthName} ${FaNum.ofInt(provider.anchor.year)}',
              CalendarView.weekly => 'هفته ${provider.weekDays.first.short} تا ${provider.weekDays.last.short}',
              CalendarView.daily => provider.selected.relativeLabel(),
            },
            onPrevious: provider.previous,
            onNext: provider.next,
            onToday: provider.selectToday,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PillToggle(
                options: const ['روزانه', 'هفتگی', 'ماهانه'],
                selectedIndex: provider.view.index,
                onChanged: (i) => provider.setView(CalendarView.values[i]),
                dense: true,
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              ChoiceChip(label: const Text('همه خدمات'), selected: provider.serviceId == null, onSelected: (_) => provider.setService(null)),
              for (final service in provider.services) ...[
                const SizedBox(width: 6),
                ChoiceChip(label: Text(service.title), selected: provider.serviceId == service.id, onSelected: (_) => provider.setService(service.id)),
              ],
            ]),
          ),
        ],
      ),
    );

    return PageScaffold(
      title: 'تقویم نوبت‌ها',
      subtitle: 'نمای روزانه، هفتگی و ماهانه',
      hugeIcon: HugeIcons.strokeRoundedCalendar03,
      actions: [
        SoftButton(label: 'بازآوری', hugeIcon: HugeIcons.strokeRoundedRefresh, onTap: provider.load),
        SolidButton(
          label: 'نوبت جدید',
          hugeIcon: HugeIcons.strokeRoundedCalendarAdd01,
          height: 42,
          onPressed: () => context.push('/appointments/new'),
        ),
      ],
      mobileActions: [
        HugeIconCircleButton(icon: HugeIcons.strokeRoundedRefresh, size: 38, iconSize: 18, onTap: provider.load),
      ],
      showBackButton: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isDesktop) ...[
            Row(
              children: [
                Expanded(
                  child: SolidButton(
                    label: 'نوبت جدید',
                    hugeIcon: HugeIcons.strokeRoundedCalendarAdd01,
                    gradient: true,
                    height: 52,
                    onPressed: () => context.push('/appointments/new'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (isDesktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: Column(children: [controls, const SizedBox(height: 12), _MonthOrDayView(provider: provider)])),
                const SizedBox(width: 12),
                Expanded(flex: 4, child: _AgendaView(provider: provider)),
              ],
            )
          else
            Column(
              children: [
                controls,
                const SizedBox(height: 12),
                _MonthOrDayView(provider: provider),
                const SizedBox(height: 12),
                _AgendaView(provider: provider),
              ],
            ),
          const SizedBox(height: 12),
          const PublicBookingHint(),
          const SizedBox(height: 6),
          Text(
            'تعطیلات هفتگی: ${provider.isHoliday(JalaliDate.today()) ? 'امروز تعطیل است' : 'بر اساس تنظیمات مجموعه'}',
            style: TextStyle(fontSize: 10, color: pal.textMuted),
          ),
        ],
      ),
    );
  }
}

/// نمای ماهانه یا جدول روز (بسته به حالت انتخاب‌شده).
class _MonthOrDayView extends StatelessWidget {
  const _MonthOrDayView({required this.provider});

  final CalendarProvider provider;

  @override
  Widget build(BuildContext context) {
    if (provider.view == CalendarView.daily) {
      final slots = provider.slotsFor(provider.selected);
      return _CalendarGlassPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'برنامه ${provider.selected.weekdayName}',
              subtitle: provider.selected.long,
            ),
            const SizedBox(height: 12),
            DayTimeline(
              slots: slots,
              onSlotTap: (slot) => context.push('/appointments/new'),
            ),
          ],
        ),
      );
    }
    return _CalendarGlassPanel(
      child: JalaliMonthGrid(
        provider: provider,
        onSelect: provider.setSelected,
        compact: MediaQuery.sizeOf(context).width < 400,
      ),
    );
  }
}

/// فهرست کارت‌های روز (نمای هفتگی/روزانه) — مطابق تصویر مرجع.
class _AgendaView extends StatefulWidget {
  const _AgendaView({required this.provider});
  final CalendarProvider provider;
  @override
  State<_AgendaView> createState() => _AgendaViewState();
}

class _AgendaViewState extends State<_AgendaView> {
  AppointmentStatus _status = AppointmentStatus.confirmed;
  @override
  Widget build(BuildContext context) {
    final provider = widget.provider;
    final pal = context.pal;
    final appointments = provider.appointmentsOn(provider.selected);
    final visible = appointments.where((a) => a.status == _status).toList();
    final statusTabs = [AppointmentStatus.completed, AppointmentStatus.confirmed, AppointmentStatus.pending, AppointmentStatus.cancelled];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: 'نوبت‌های ${provider.selected.weekdayName}', subtitle: provider.selected.long, actionLabel: 'نوبت جدید', onAction: () => context.push('/appointments/new')),
        const SizedBox(height: 10),
        _CalendarGlassPanel(
          padding: const EdgeInsets.all(10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final status in statusTabs) ...[
                  Builder(builder: (context) {
                    final selected = _status == status;
                    final count = appointments.where((a) => a.status == status).length;
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() => _status = status),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: selected ? status.color : pal.surfaceAlt,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? status.color : pal.border,
                            width: selected ? 1.4 : 1,
                          ),
                          boxShadow: selected
                              ? [BoxShadow(color: status.color.withValues(alpha: 0.18), blurRadius: 9, offset: const Offset(0, 3))]
                              : const [],
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (status == AppointmentStatus.pending && count > 0) ...[
                            Container(
                              width: 7, height: 7,
                              decoration: BoxDecoration(
                                color: selected ? Colors.white : const Color(0xFFEF4444),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            status.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                              color: selected ? Colors.white : pal.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            FaNum.ofInt(count),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: selected ? Colors.white : pal.textPrimary,
                            ),
                          ),
                        ]),
                      ),
                    );
                  }),
                  const SizedBox(width: 6),
                ],
              ]),
            ),
            const SizedBox(height: 10),
            if (provider.loading)
              const LoadingState(kind: SkeletonKind.appointments)
            else if (visible.isEmpty)
              EmptyState(title: 'نوبت ${_status.label} برای این روز وجود ندارد', description: 'با انتخاب تب دیگر، وضعیت‌های دیگر نوبت‌های همین روز را ببینید.', compact: true)
            else
              for (final appointment in visible)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppointmentTile(appointment: appointment, dense: true, onTap: () => context.push('/appointments/${appointment.id}'), onCustomerTap: () => context.push('/customers/${appointment.customerId}')),
                ),
          ]),
        ),
      ],
    );
  }
}


/// پوسته شیشه‌ای خنثی برای پنل‌های اصلی تقویم؛ مستقل از رنگ تم روشن/تیره.
class _CalendarGlassPanel extends StatelessWidget {
  const _CalendarGlassPanel({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final pal = context.pal;
    return LiquidGlassLayer(
      settings: LiquidGlassSettings.ios27Regular(
        brightness: brightness,
        tintAmount: 0.14,
      ),
      defaultAppearance: LiquidGlassAppearance.ios27Regular(
        brightness: brightness,
      ),
      child: LiquidGlass(
        shape: const LiquidRoundedSuperellipse(borderRadius: 18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: pal.border.withValues(alpha: 0.55),
              width: 0.8,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
