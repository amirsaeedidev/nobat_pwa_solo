import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../core/widgets/activity_tile.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../core/widgets/sensitive_operation_dialog.dart';
import '../../../../data/models/activity_log.dart';
import '../../../../data/models/enums.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../providers/activity_provider.dart';

/// گزارش فعالیت‌های سیستم با فیلتر نوع رویداد.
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

    final grouped = <String, List<ActivityLog>>{};
    for (final log in provider.logs) {
      final key = JalaliDate.fromDateTime(log.createdAt).long;
      grouped.putIfAbsent(key, () => []).add(log);
    }

    return PageScaffold(
      title: 'گزارش فعالیت‌ها',
      subtitle: 'ردگیری همه رویدادهای سیستم',
      hugeIcon: HugeIcons.strokeRoundedActivity01,
      bottomContentPadding: 104,
      actions: [
        SoftButton(label: 'بازآوری', onTap: provider.load),
      ],
      child: LiquidGlassLayer(
        settings: LiquidGlassSettings.ios27Regular(
          brightness: Theme.of(context).brightness,
          tintAmount: 0.24,
        ),
        defaultAppearance: LiquidGlassAppearance.ios27Regular(
          brightness: Theme.of(context).brightness,
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ActivityGlassCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ActivitySearchField(
                  controller: _searchController,
                  hint: 'جست‌وجو در عنوان یا توضیح رویداد...',
                  onChanged: provider.search,
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _TypeChip(
                        label: 'همه رویدادها',
                        selected: provider.type == null,
                        onTap: () => provider.filterType(null),
                      ),
                      for (final type in ActivityType.values) ...[
                        const SizedBox(width: 6),
                        _TypeChip(
                          label: type.label,
                          icon: type.hugeIcon,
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
          const SizedBox(height: 12),
          if (provider.loading)
            const LoadingState()
          else if (provider.logs.isEmpty)
            const _ActivityEmptyState()
          else
            for (final entry in grouped.entries) ...[
              _ActivityGlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: SectionHeader(title: entry.key)),
                        const Spacer(),
                        CountPill(value: entry.value.length),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final log in entry.value) ...[
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: _ActivityGlassRow(log: log)),
                        if (provider.canUndo(log)) HugeIconCircleButton(
                          icon: HugeIcons.strokeRoundedArrowLeft01,
                          size: 38,
                          iconSize: 18,
                          color: pal.primaryBright,
                          tooltip: 'بازگردانی این تغییر',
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
                              'زمان': '${Fmt.jalaliDate(log.createdAt)}، ${Fmt.time(log.createdAt.hour, log.createdAt.minute)}',
                              if (log.idempotencyKey != null) 'کلید یکتا': log.idempotencyKey!,
                            },
                            isReversible: true,
                            confirmLabel: 'بازگردانی واقعی',
                          );
                          if (confirmed != true || !context.mounted) return;
                          final success = await provider.undo(log);
                          if (context.mounted) AppToast.show(context, success ? 'تغییر بازگردانی شد' : 'بازگردانی امکان‌پذیر نیست');
                        }),
                      ]),
                      if (log != entry.value.last)
                        Divider(color: pal.border.withValues(alpha: 0.5), height: 1),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          const SizedBox(height: 4),
          Text(
            'آخرین به‌روزرسانی: ${Fmt.time(DateTime.now().hour, DateTime.now().minute)}',
            style: TextStyle(fontSize: 10, color: pal.textMuted),
          ),
        ],
      ),
          ),
        ),
      ),
    );
  }
}

class _ActivityGlassCard extends StatelessWidget {
  const _ActivityGlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return LiquidGlass(
      shape: const LiquidRoundedSuperellipse(borderRadius: 22),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: pal.surface.withValues(alpha: pal.isDark ? 0.34 : 0.44),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: pal.isDark
                ? Colors.white.withValues(alpha: 0.16)
                : pal.border.withValues(alpha: 0.68),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: pal.isDark ? 0.16 : 0.055),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: child,
      ),
    );
  }
}

class _ActivityGlassRow extends StatelessWidget {
  const _ActivityGlassRow({required this.log});

  final ActivityLog log;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: LiquidGlass(
        shape: const LiquidRoundedSuperellipse(borderRadius: 16),
        child: Container(
          decoration: BoxDecoration(
            color: pal.surfaceAlt.withValues(alpha: pal.isDark ? 0.26 : 0.36),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: pal.border.withValues(alpha: 0.60)),
          ),
          child: ActivityTile(log: log),
        ),
      ),
    );
  }
}

class _ActivitySearchField extends StatelessWidget {
  const _ActivitySearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      decoration: BoxDecoration(
        color: pal.surfaceAlt.withValues(alpha: pal.isDark ? 0.30 : 0.42),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: pal.border.withValues(alpha: 0.72)),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.right,
        style: TextStyle(
          fontSize: 13,
          color: pal.textPrimary,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintTextDirection: TextDirection.rtl,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
          prefixIcon: Padding(
            padding: const EdgeInsets.all(13),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedSearch01,
              size: 19,
              color: pal.primaryBright,
            ),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 44),
          suffixIcon: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              if (value.text.isEmpty) return const SizedBox.shrink();
              return IconButton(
                tooltip: 'پاک کردن جست‌وجو',
                onPressed: () {
                  controller.clear();
                  onChanged('');
                },
                icon: HugeIcon(
                  icon: HugeIcons.strokeRoundedCancel01,
                  size: 17,
                  color: pal.textMuted,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ActivityEmptyState extends StatelessWidget {
  const _ActivityEmptyState();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 18),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: pal.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(19),
                border: Border.all(color: pal.primary.withValues(alpha: 0.22)),
              ),
              alignment: Alignment.center,
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedActivity01,
                size: 28,
                color: pal.primaryBright,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'رویدادی یافت نشد',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: pal.textPrimary,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'فیلتر نوع رویداد یا عبارت جست‌وجو را تغییر دهید.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: pal.textMuted),
            ),
          ],
        ),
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
    return LiquidGlass(
      shape: const LiquidRoundedSuperellipse(borderRadius: 14),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? tint.withValues(alpha: pal.isDark ? 0.24 : 0.18)
                : pal.surface.withValues(alpha: pal.isDark ? 0.24 : 0.38),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: selected ? tint.withValues(alpha: 0.88) : pal.border.withValues(alpha: 0.78),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                HugeIcon(icon: icon!, size: 13, color: tint),
                const SizedBox(width: 4),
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
      ),
    );
  }
}
