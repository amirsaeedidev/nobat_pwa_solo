import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/models/enums.dart';
import '../../../../data/models/appointment.dart';
import '../../../appointments/presentation/widgets/appointment_tile.dart';
import '../providers/calendar_provider.dart';
import '../widgets/calendar_widgets.dart';

/// تقویم شمسی نوبت‌ها با نمای روزانه، هفتگی و ماهانه.
class CalendarPage extends StatelessWidget {
  const CalendarPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<CalendarProvider>();
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;

    final controls = _CalendarControls(provider: provider);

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
                Expanded(flex: 4, child: RepaintBoundary(child: _AgendaView(provider: provider))),
              ],
            )
          else
            Column(
              children: [
                controls,
                const SizedBox(height: 12),
                _MonthOrDayView(provider: provider),
                const SizedBox(height: 12),
                RepaintBoundary(child: _AgendaView(provider: provider)),
              ],
            ),
        ],
      ),
    );
  }
}

/// کنترل‌های تقویم مستقل از رندر Agenda و جدول روز.
class _CalendarControls extends StatelessWidget {
  const _CalendarControls({required this.provider});
  final CalendarProvider provider;

  @override
  Widget build(BuildContext context) {
    context.select<CalendarProvider, Object?>((p) => (
      p.view, p.anchor, p.selected, p.services, p.serviceId,
    ));
    return _CalendarGlassPanel(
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
          SizedBox(
            width: double.infinity,
            child: PillToggle(
              options: const ['روزانه', 'هفتگی', 'ماهانه'],
              selectedIndex: provider.view.index,
              onChanged: (i) => provider.setView(CalendarView.values[i]),
              dense: true,
              expanded: true,
            ),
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
  }
}

/// نمای ماهانه یا جدول روز (بسته به حالت انتخاب‌شده).
class _MonthOrDayView extends StatelessWidget {
  const _MonthOrDayView({required this.provider});

  final CalendarProvider provider;

  @override
  Widget build(BuildContext context) {
    context.select<CalendarProvider, Object?>((p) => (
      p.view, p.anchor, p.selected, p.appointments, p.serviceId, p.loading,
    ));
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
  static const _statusTabs = <AppointmentStatus>[
    AppointmentStatus.completed,
    AppointmentStatus.confirmed,
    AppointmentStatus.pending,
    AppointmentStatus.cancelled,
  ];

  @override
  Widget build(BuildContext context) {
    final provider = widget.provider;
    context.select<CalendarProvider, Object?>((p) => (
      p.selected, p.appointments, p.serviceId, p.loading,
    ));
    final appointments = provider.appointmentsOn(provider.selected);
    final statusCounts = <AppointmentStatus, int>{};
    final visible = <Appointment>[];
    for (final appointment in appointments) {
      statusCounts.update(appointment.status, (count) => count + 1, ifAbsent: () => 1);
      if (appointment.status == _status) visible.add(appointment);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'نوبت‌های ${provider.selected.weekdayName}',
          subtitle: provider.selected.long,
          trailing: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => context.push('/appointments/new'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedAdd01,
                    size: 16,
                    color: context.pal.textPrimary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'نوبت جدید',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w900,
                      color: context.pal.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _CalendarGlassPanel(
          padding: const EdgeInsets.all(10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                height: 50,
                padding: const EdgeInsetsDirectional.fromSTEB(5, 4, 5, 4),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    _status.color.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.07 : 0.045),
                    Colors.white.withValues(
                      alpha: Theme.of(context).brightness == Brightness.dark ? 0.035 : 0.24,
                    ),
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _status.color.withValues(alpha: 0.32),
                    width: 0.9,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        for (final status in _statusTabs) ...[
                          _ChromeAppointmentTab(
                            status: status,
                            selected: _status == status,
                            count: statusCounts[status] ?? 0,
                            onTap: () {
                              if (_status == status) return;
                              setState(() => _status = status);
                            },
                          ),
                          const SizedBox(width: 4),
                        ],
                      ],
                    ),
                  ),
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
                    _AgendaEmptyState(status: _status)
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


/// حالت خالی اختصاصی تب‌های نوبت؛ آیکون تقویم کاربر با قاب Liquid Glass.
class _AgendaEmptyState extends StatelessWidget {
  const _AgendaEmptyState({required this.status});

  final AppointmentStatus status;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiquidGlassLayer(
            settings: LiquidGlassSettings.ios27Regular(
              brightness: brightness,
              tintAmount: 0.42,
            ),
            defaultAppearance: LiquidGlassAppearance.ios27Regular(
              brightness: brightness,
            ),
            child: LiquidGlass(
              shape: const LiquidRoundedSuperellipse(borderRadius: 34),
              shadows: [
                BoxShadow(
                  color: status.color.withValues(alpha: 0.18),
                  blurRadius: 18,
                  offset: const Offset(0, 5),
                ),
              ],
              child: Container(
                width: 72,
                height: 72,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      status.color.withValues(alpha: isDark ? 0.28 : 0.18),
                      status.color.withValues(alpha: isDark ? 0.13 : 0.08),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: status.color.withValues(alpha: isDark ? 0.58 : 0.48),
                    width: 1,
                  ),
                ),
                child: HugeIcon(
                  icon: HugeIcons.strokeRoundedCalendarUser,
                  size: 32,
                  color: status.color,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'نوبت ${status.label} برای این روز وجود ندارد',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: pal.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'با انتخاب تب دیگر، وضعیت‌های دیگر نوبت‌های همین روز را ببینید.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.7,
              color: pal.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// تب وضعیت نوبت با ظاهر مرورگری و گوشه‌های گرد در هر چهار سمت.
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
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
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: selected
                    ? status.color.withValues(alpha: isDark ? 0.48 : 0.54)
                    : pal.border.withValues(alpha: isDark ? 0.24 : 0.38),
                width: 0.7,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: status.color.withValues(alpha: isDark ? 0.30 : 0.22),
                        blurRadius: 9,
                        offset: const Offset(0, 2),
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
                        color: (selected ? Colors.white : status.color).withValues(alpha: selected ? 0.38 : 0.22),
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
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                    color: selected ? Colors.white : pal.textPrimary,
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  constraints: const BoxConstraints(minWidth: 20, minHeight: 19),
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.22)
                        : status.color.withValues(alpha: isDark ? 0.22 : 0.16),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    FaNum.ofInt(count),
                    style: TextStyle(
                      fontSize: 9.5,
                      height: 1,
                      fontWeight: FontWeight.w900,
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
