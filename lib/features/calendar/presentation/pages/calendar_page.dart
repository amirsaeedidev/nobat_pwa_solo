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
            onRefresh: provider.load,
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
      showBackButton: false,
      bottomContentPadding: 84,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'برنامه ${provider.selected.weekdayName}',
              subtitle: provider.selected.long,
            ),
            const SizedBox(height: 8),
            DayTimeline(
              slots: slots,
              onSlotTap: (slot) => context.push('/appointments/new'),
            ),
          ],
        ),
      );
    }
    return _CalendarGlassPanel(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
            Container(
              height: 50,
              padding: const EdgeInsetsDirectional.fromSTEB(5, 5, 5, 0),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  _status.color.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.07 : 0.045),
                  Colors.white.withValues(
                    alpha: Theme.of(context).brightness == Brightness.dark ? 0.035 : 0.24,
                  ),
                ),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                border: Border(
                  bottom: BorderSide(color: _status.color.withValues(alpha: 0.28)),
                ),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final status in statusTabs) ...[
                      _ChromeAppointmentTab(
                        status: status,
                        selected: _status == status,
                        count: appointments.where((a) => a.status == status).length,
                        onTap: () => setState(() => _status = status),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeInOutCubic,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    _status.color.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.22 : 0.14),
                    _status.color.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.10 : 0.065),
                  ],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _status.color.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.38 : 0.28),
                  width: 0.9,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (provider.loading)
                    const LoadingState(kind: SkeletonKind.appointments)
                  else if (visible.isEmpty)
                    EmptyState(
                      title: 'نوبت ${_status.label} برای این روز وجود ندارد',
                      description: 'با انتخاب تب دیگر، وضعیت‌های دیگر نوبت‌های همین روز را ببینید.',
                      compact: true,
                    )
                  else
                    for (final appointment in visible)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppointmentTile(
                          appointment: appointment,
                          dense: true,
                          liquidGlass: true,
                          onTap: () => context.push('/appointments/${appointment.id}'),
                          onCustomerTap: () => context.push('/customers/${appointment.customerId}'),
                        ),
                      ),
                ],
              ),
            ),
          ]),
        ),
      ],
    );
  }
}


/// تب وضعیت نوبت با ظاهر تب‌های مرورگر؛ تب فعال به سطح محتوای زیر متصل دیده می‌شود.
class _ChromeAppointmentTab extends StatelessWidget {
  const _ChromeAppointmentTab({
    required this.status,
    required this.selected,
    required this.count,
    required this.onTap,
  });

  final AppointmentStatus status;
  final bool selected;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inactiveFill = Colors.white.withValues(alpha: isDark ? 0.025 : 0.10);
    final activeTop = Color.alphaBlend(
      Colors.white.withValues(alpha: isDark ? 0.20 : 0.25),
      status.color,
    );
    final activeBottom = Color.alphaBlend(
      Colors.black.withValues(alpha: isDark ? 0.06 : 0.10),
      status.color,
    );
    final outline = Colors.white.withValues(alpha: isDark ? 0.62 : 0.72);

    return LiquidGlass(
      shape: const LiquidRoundedSuperellipse(borderRadius: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 210),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minWidth: 88, minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? null : inactiveFill,
              gradient: selected
                  ? LinearGradient(
                      colors: [activeTop, activeBottom],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
              border: Border(
                top: BorderSide(color: selected ? outline : Colors.transparent, width: 1),
                left: BorderSide(color: selected ? outline : Colors.transparent, width: 1),
                right: BorderSide(color: selected ? outline : Colors.transparent, width: 1),
                bottom: BorderSide(
                  color: selected ? status.color.withValues(alpha: 0.72) : Colors.transparent,
                  width: 1,
                ),
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: status.color.withValues(alpha: isDark ? 0.38 : 0.30),
                        blurRadius: 13,
                        spreadRadius: 0.5,
                        offset: const Offset(0, -2),
                      ),
                    ]
                  : const [],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: selected ? Colors.white : status.color,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (selected ? Colors.white : status.color).withValues(alpha: selected ? 0.45 : 0.25),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  status.label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? Colors.white : pal.textSecondary,
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  constraints: const BoxConstraints(minWidth: 20, minHeight: 19),
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? Colors.white.withValues(alpha: 0.22) : status.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    FaNum.ofInt(count),
                    style: TextStyle(
                      fontSize: 9.5,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.white : status.color,
                    ),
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
