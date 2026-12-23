import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../core/widgets/activity_tile.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../core/widgets/sensitive_operation_dialog.dart';
import '../../../../data/models/activity_log.dart';
import '../../../../data/models/enums.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../providers/activity_provider.dart';

/// گزارش فعالیت‌های سیستم با فیلتر نوع رویداد و ظاهر Liquid Glass.
class ActivityLogsPage extends StatefulWidget {
  const ActivityLogsPage({super.key});

  @override
  State<ActivityLogsPage> createState() => _ActivityLogsPageState();
}

class _ActivityLogsPageState extends State<ActivityLogsPage> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<NotificationsProvider>().markAllSeen();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.read<ActivityProvider>();
    context.select<ActivityProvider, Object?>((p) => (p.logs, p.type, p.query, p.loading));
    final pal = context.pal;
    final brightness = pal.isDark ? Brightness.dark : Brightness.light;

    final grouped = <String, List<ActivityLog>>{};
    for (final log in provider.logs) {
      final key = JalaliDate.fromDateTime(log.createdAt).long;
      grouped.putIfAbsent(key, () => []).add(log);
    }

    final refreshAction = _ActivityRefreshAction(onTap: provider.load);

    return PageScaffold(
      title: 'گزارش فعالیت‌ها',
      subtitle: 'ردگیری همه رویدادهای سیستم',
      hugeIcon: HugeIcons.strokeRoundedActivity01,
      bottomContentPadding: 104,
      actions: [refreshAction],
      mobileActions: [refreshAction],
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: LiquidGlassLayer(
          settings: LiquidGlassSettings.ios27Regular(
            brightness: brightness,
            tintAmount: 0.20,
          ),
          defaultAppearance: LiquidGlassAppearance.ios27Regular(
            brightness: brightness,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ActivityGlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ActivitySearchField(
                      controller: _searchController,
                      onChanged: provider.search,
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _TypeChip(
                            label: 'همه رویدادها',
                            icon: HugeIcons.strokeRoundedActivity01,
                            selected: provider.type == null,
                            onTap: () => provider.filterType(null),
                          ),
                          for (final type in ActivityType.values) ...[
                            const SizedBox(width: 7),
                            _TypeChip(
                              label: type.label,
                              icon: activityTypeHugeIcon(type),
                              color: type.color,
                              selected: provider.type == type,
                              onTap: () => provider.filterType(type),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (provider.loading)
                _ActivityLoadingState(color: pal.primaryBright, textColor: pal.textMuted)
              else if (provider.logs.isEmpty)
                const _ActivityEmptyState()
              else
                for (final entry in grouped.entries) ...[
                  _ActivityGlassPanel(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SectionHeader(
                                title: entry.key,
                                accent: pal.primaryBright,
                              ),
                            ),
                            const SizedBox(width: 8),
                            CountPill(value: entry.value.length),
                          ],
                        ),
                        const SizedBox(height: 9),
                        for (final log in entry.value) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: ActivityTile(log: log)),
                              if (provider.canUndo(log))
                                _ActivityUndoAction(
                                  onTap: () async {
                                    final confirmed = await showSensitiveOperationDialog(
                                      context,
                                      title: 'تأیید بازگردانی تغییر',
                                      description: 'رکورد به آخرین وضعیت ثبت‌شده قبل از این عملیات بازمی‌گردد. اگر عملیات وابسته جدیدتری انجام شده باشد، سیستم اجازه بازگردانی ناسازگار نمی‌دهد.',
                                      recordDetails: {
                                        'عملیات': log.title,
                                        'نوع عملیات': log.operationLabel,
                                        'رکورد': log.entityName,
                                        'شناسه رکورد': log.entityId.isEmpty ? 'ثبت نشده' : log.entityId,
                                        'ثبت‌کننده': log.actor,
                                        'زمان': Fmt.jalaliDate(log.createdAt) + '، ' +
                                            Fmt.time(log.createdAt.hour, log.createdAt.minute),
                                        if (log.idempotencyKey != null) 'کلید یکتا': log.idempotencyKey!,
                                      },
                                      isReversible: true,
                                      confirmLabel: 'بازگردانی واقعی',
                                    );
                                    if (confirmed != true || !context.mounted) return;
                                    final success = await provider.undo(log);
                                    if (context.mounted) {
                                      AppToast.show(
                                        context,
                                        success ? 'تغییر بازگردانی شد' : 'بازگردانی امکان‌پذیر نیست',
                                      );
                                    }
                                  },
                                ),
                            ],
                          ),
                          if (log != entry.value.last)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(start: 44),
                              child: Divider(
                                color: pal.border.withValues(alpha: 0.48),
                                height: 1,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              const SizedBox(height: 4),
              Text(
                'آخرین به‌روزرسانی: ' +
                    Fmt.time(DateTime.now().hour, DateTime.now().minute),
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 10, color: pal.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivityGlassPanel extends StatelessWidget {
  const _ActivityGlassPanel({
    required this.child,
    this.padding = const EdgeInsets.all(12),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return LiquidGlass(
      shape: const LiquidRoundedSuperellipse(borderRadius: 22),
      shadows: [
        BoxShadow(
          color: Colors.black.withValues(alpha: pal.isDark ? 0.16 : 0.045),
          offset: const Offset(0, 5),
          blurRadius: 18,
        ),
      ],
      child: Container(
        decoration: BoxDecoration(
          color: pal.surface.withValues(alpha: pal.isDark ? 0.42 : 0.58),
          border: Border.all(
            color: pal.border.withValues(alpha: pal.isDark ? 0.72 : 0.68),
          ),
          borderRadius: BorderRadius.circular(22),
        ),
        padding: padding,
        child: child,
      ),
    );
  }
}

class _ActivitySearchField extends StatelessWidget {
  const _ActivitySearchField({
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
      style: TextStyle(fontSize: 12.5, color: pal.textPrimary),
      decoration: InputDecoration(
        hintText: 'جست‌وجو در عنوان یا توضیح رویداد...',
        hintStyle: TextStyle(fontSize: 11.5, color: pal.textMuted),
        prefixIcon: Padding(
          padding: const EdgeInsetsDirectional.only(start: 13, end: 9),
          child: HugeIcon(
            icon: HugeIcons.strokeRoundedSearch01,
            size: 19,
            color: pal.primaryBright,
          ),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 42, minHeight: 44),
        suffixIcon: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            if (value.text.isEmpty) return const SizedBox.shrink();
            return IconButton(
              tooltip: 'پاک کردن جست‌وجو',
              icon: HugeIcon(
                icon: HugeIcons.strokeRoundedCancel01,
                size: 17,
                color: pal.textMuted,
              ),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            );
          },
        ),
        filled: true,
        fillColor: pal.surfaceAlt.withValues(alpha: pal.isDark ? 0.42 : 0.52),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: pal.border.withValues(alpha: 0.58)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: pal.primaryBright.withValues(alpha: 0.85), width: 1.2),
        ),
      ),
    );
  }
}

class _ActivityRefreshAction extends StatelessWidget {
  const _ActivityRefreshAction({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: pal.primary.withValues(alpha: pal.isDark ? 0.22 : 0.12),
            border: Border.all(color: pal.primaryBright.withValues(alpha: 0.32)),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              HugeIcon(
                icon: HugeIcons.strokeRoundedCircleArrowReload01,
                size: 16,
                color: pal.primaryBright,
              ),
              const SizedBox(width: 6),
              Text(
                'بازآوری',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: pal.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivityUndoAction extends StatelessWidget {
  const _ActivityUndoAction({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4, top: 5),
      child: Tooltip(
        message: 'بازگردانی این تغییر',
        child: Material(
          color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: pal.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: pal.primary.withValues(alpha: 0.22)),
            ),
            alignment: Alignment.center,
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedUndo02,
              size: 17,
              color: pal.primaryBright,
            ),
          ),
          ),
        ),
      ),
    );
  }
}

class _ActivityLoadingState extends StatelessWidget {
  const _ActivityLoadingState({
    required this.color,
    required this.textColor,
  });

  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return _ActivityGlassPanel(
      child: Column(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: color),
          ),
          const SizedBox(height: 10),
          Text(
            'در حال دریافت فعالیت‌ها...',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: textColor),
          ),
        ],
      ),
    );
  }
}

class _ActivityEmptyState extends StatelessWidget {
  const _ActivityEmptyState();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return _ActivityGlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: Column(
        children: [
          HugeIcon(
            icon: HugeIcons.strokeRoundedActivity01,
            size: 34,
            color: pal.textMuted,
          ),
          const SizedBox(height: 10),
          Text(
            'رویدادی یافت نشد',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: pal.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'فیلتر نوع رویداد یا عبارت جست‌وجو را تغییر دهید.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: pal.textMuted, height: 1.7),
          ),
        ],
      ),
    );
  }
}

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final List<List<dynamic>>? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final tint = color ?? pal.primaryBright;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? tint.withValues(alpha: pal.isDark ? 0.25 : 0.17)
              : pal.surface.withValues(alpha: pal.isDark ? 0.22 : 0.36),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: selected ? tint.withValues(alpha: 0.92) : pal.border.withValues(alpha: 0.70),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              HugeIcon(
                icon: icon!,
                size: 14,
                color: selected ? tint : pal.textMuted,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? pal.textPrimary : pal.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
