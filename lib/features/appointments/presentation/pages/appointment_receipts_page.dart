import 'dart:async';

import 'package:flutter/material.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../features/dashboard/presentation/widgets/dashboard_glass.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../data/models/appointment_receipt.dart';
import '../providers/appointments_provider.dart';
import '../widgets/appointment_receipt_review_section.dart';

/// همه رسیدهای پرداخت: در انتظار بررسی، تأییدشده و ردشده.
class AppointmentReceiptsPage extends StatelessWidget {
  const AppointmentReceiptsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<AppointmentsProvider>();
    return DefaultTabController(
      length: 3,
      child: PageScaffold(
        title: 'رسیدها',
        subtitle: 'سوابق رسیدهای تأییدشده و ردشده',
        icon: Icons.payments_rounded,
        showBackButton: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _LiquidReceiptTabs(),
            const SizedBox(height: 12),
            SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.62,
              child: TabBarView(
                children: [
                  _PendingReceiptsList(provider: provider),
                  _ReceiptHistoryList(provider: provider, status: 'approved'),
                  _ReceiptHistoryList(provider: provider, status: 'rejected'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class _LiquidReceiptTabs extends StatefulWidget {
  const _LiquidReceiptTabs();

  @override
  State<_LiquidReceiptTabs> createState() => _LiquidReceiptTabsState();
}

class _LiquidReceiptTabsState extends State<_LiquidReceiptTabs> {
  TabController? _controller;
  int _selectedIndex = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DefaultTabController.of(context);
    if (identical(controller, _controller)) return;
    _controller?.removeListener(_handleControllerChanged);
    _controller = controller;
    _selectedIndex = controller.index;
    controller.addListener(_handleControllerChanged);
  }

  void _handleControllerChanged() {
    final nextIndex = _controller?.index ?? 0;
    if (nextIndex == _selectedIndex || !mounted) return;
    setState(() => _selectedIndex = nextIndex);
  }

  @override
  void dispose() {
    _controller?.removeListener(_handleControllerChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    const labels = ['در انتظار', 'تأیید شده', 'رد شده'];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DashboardGlassClip(
      radius: 999,
      child: LiquidGlassLayer(
        settings: DashboardGlassStyle.settings(context),
        defaultAppearance: DashboardGlassStyle.appearance(context),
        child: Container(
          height: 52,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: DashboardGlassStyle.surface(context, darkAlpha: 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: pal.border.withValues(
                alpha: DashboardGlassStyle.borderAlpha(context),
              ),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tabWidth = constraints.maxWidth / labels.length;
              final alignment = switch (_selectedIndex) {
                0 => AlignmentDirectional.centerStart,
                1 => Alignment.center,
                _ => AlignmentDirectional.centerEnd,
              };
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedAlign(
                    alignment: alignment,
                    duration: const Duration(milliseconds: 520),
                    curve: Curves.elasticOut,
                    child: SizedBox(
                      width: tabWidth,
                      height: 44,
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(_selectedIndex),
                        tween: Tween<double>(begin: 0.88, end: 1),
                        duration: const Duration(milliseconds: 620),
                        curve: Curves.elasticOut,
                        builder: (context, scale, child) => Transform.scale(
                          scale: scale,
                          child: child,
                        ),
                        child: LiquidGlass(
                          shape: const LiquidRoundedSuperellipse(
                            borderRadius: 999,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: DashboardGlassStyle.surface(
                                context,
                                darkAlpha: 0.34,
                              ),
                              gradient: LinearGradient(
                                begin: AlignmentDirectional.topStart,
                                end: AlignmentDirectional.bottomEnd,
                                colors: [
                                  pal.primary.withValues(
                                    alpha: isDark ? 0.36 : 0.20,
                                  ),
                                  pal.primaryBright.withValues(
                                    alpha: isDark ? 0.18 : 0.12,
                                  ),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: pal.primaryBright.withValues(
                                  alpha: isDark ? 0.70 : 0.52,
                                ),
                              ),
                              boxShadow: AppShadows.glow(
                                pal.primary,
                                opacity: 0.20,
                                blur: 14,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var index = 0; index < labels.length; index++)
                        Expanded(
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () => _controller?.animateTo(
                                index,
                                duration: const Duration(milliseconds: 460),
                                curve: Curves.easeOutCubic,
                              ),
                              child: SizedBox(
                                height: 44,
                                child: Center(
                                  child: AnimatedDefaultTextStyle(
                                    duration: const Duration(milliseconds: 180),
                                    style: TextStyle(
                                      color: _selectedIndex == index
                                          ? pal.textPrimary
                                          : pal.textMuted,
                                      fontSize: 11,
                                      fontWeight: _selectedIndex == index
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                    ),
                                    child: Text(labels[index]),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}


class _PendingReceiptsList extends StatefulWidget {
  const _PendingReceiptsList({required this.provider});
  final AppointmentsProvider provider;

  @override
  State<_PendingReceiptsList> createState() => _PendingReceiptsListState();
}

class _PendingReceiptsListState extends State<_PendingReceiptsList> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.provider.refreshReceipts());
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return AnimatedBuilder(
      animation: widget.provider,
      builder: (context, _) {
        final receipts = widget.provider.pendingReceipts;
        if (widget.provider.receiptsLoading && receipts.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (widget.provider.receiptLoadNotice != null && receipts.isEmpty) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(widget.provider.receiptLoadNotice!, textAlign: TextAlign.center,
                style: TextStyle(color: pal.danger, fontSize: 11)),
              TextButton.icon(onPressed: widget.provider.refreshReceipts,
                icon: const Icon(Icons.refresh_rounded, size: 16), label: const Text('تلاش مجدد')),
            ]),
          );
        }
        if (receipts.isEmpty) {
          return Center(child: Text('رسید جدیدی برای بررسی وجود ندارد.',
            style: TextStyle(fontSize: 12, color: pal.textMuted)));
        }
        return RefreshIndicator(
          onRefresh: widget.provider.refreshReceipts,
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 20),
            itemCount: receipts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) => AppointmentReceiptReviewCard(
              receipt: receipts[index],
              provider: widget.provider,
              canApprove: true,
              canReject: true,
            ),
          ),
        );
      },
    );
  }
}

class _ReceiptHistoryList extends StatelessWidget {
  const _ReceiptHistoryList({required this.provider, required this.status});

  final AppointmentsProvider provider;
  final String status;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return AnimatedBuilder(
      animation: provider,
      builder: (context, _) {
        final receipts = provider.receipts
            .where((receipt) => receipt.status == status)
            .toList(growable: false);
        if (provider.receiptsLoading && receipts.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (provider.receiptLoadNotice != null && receipts.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  provider.receiptLoadNotice!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: pal.danger, fontSize: 11),
                ),
                TextButton.icon(
                  onPressed: provider.refreshReceipts,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('تلاش مجدد'),
                ),
              ],
            ),
          );
        }
        if (receipts.isEmpty) {
          return Center(
            child: Text(
              status == 'approved'
                  ? 'رسید تأییدشده‌ای ثبت نشده است.'
                  : 'رسید ردشده‌ای ثبت نشده است.',
              style: TextStyle(fontSize: 12, color: pal.textMuted),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: provider.refreshReceipts,
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 20),
            itemCount: receipts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 9),
            itemBuilder: (context, index) => _ReceiptHistoryCard(
              receipt: receipts[index],
              approved: status == 'approved',
            ),
          ),
        );
      },
    );
  }
}

class _ReceiptHistoryCard extends StatelessWidget {
  const _ReceiptHistoryCard({required this.receipt, required this.approved});

  final AppointmentReceipt receipt;
  final bool approved;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final local = receipt.submittedAt.toLocal();
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(receipt.appointment.customerName,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: pal.textPrimary)),
              ),
              StatusBadge(
                label: approved ? 'تأیید شده' : 'رد شده',
                color: approved ? pal.success : pal.danger,
                dense: true,
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(receipt.appointment.serviceName,
            style: TextStyle(fontSize: 10.5, color: pal.textSecondary)),
          const SizedBox(height: 8),
          Text(
            'دریافت: ${JalaliDate.fromDateTime(local).long} · ${Fmt.time(local.hour, local.minute)}',
            style: TextStyle(fontSize: 10, color: pal.textMuted),
          ),
          if (!approved && (receipt.rejectionReason?.trim().isNotEmpty ?? false)) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: pal.danger.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Text('علت رد: ${receipt.rejectionReason}', style: TextStyle(fontSize: 11, color: pal.danger)),
            ),
          ],
          const SizedBox(height: 10),
          Center(
            child: GestureDetector(
              onTap: () => showDialog<void>(
                context: context,
                builder: (dialogContext) => Dialog(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 4,
                      child: Image.network(receipt.imageUrl, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: SizedBox(
                  width: double.infinity,
                  height: 230,
                  child: Image.network(receipt.imageUrl, fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Center(
                      child: Icon(Icons.broken_image_outlined, color: pal.textMuted),
                    )),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
