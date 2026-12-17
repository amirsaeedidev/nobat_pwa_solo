import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/jalali.dart';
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
            AppCard(
              padding: const EdgeInsets.all(5),
              child: TabBar(
                tabs: const [
                  Tab(text: 'در انتظار'),
                  Tab(text: 'تأیید شده'),
                  Tab(text: 'رد شده'),
                ],
                labelColor: context.pal.primaryBright,
                unselectedLabelColor: context.pal.textMuted,
                indicatorColor: context.pal.primaryBright,
                dividerColor: Colors.transparent,
              ),
            ),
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

class _ReceiptHistoryList extends StatefulWidget {
  const _ReceiptHistoryList({required this.provider, required this.status});

  final AppointmentsProvider provider;
  final String status;

  @override
  State<_ReceiptHistoryList> createState() => _ReceiptHistoryListState();
}

class _ReceiptHistoryListState extends State<_ReceiptHistoryList> {
  late Future<List<AppointmentReceipt>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.provider.receiptsByStatus(widget.status);
  }

  @override
  void didUpdateWidget(covariant _ReceiptHistoryList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) {
      _future = widget.provider.receiptsByStatus(widget.status);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return FutureBuilder<List<AppointmentReceipt>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('بارگذاری رسیدها انجام نشد.', style: TextStyle(color: pal.danger)));
        }
        final receipts = snapshot.data ?? const <AppointmentReceipt>[];
        if (receipts.isEmpty) {
          return Center(
            child: Text(
              widget.status == 'approved' ? 'رسید تأییدشده‌ای ثبت نشده است.' : 'رسید ردشده‌ای ثبت نشده است.',
              style: TextStyle(fontSize: 12, color: pal.textMuted),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            final next = widget.provider.receiptsByStatus(widget.status);
            setState(() => _future = next);
            await next;
          },
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 20),
            itemCount: receipts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 9),
            itemBuilder: (context, index) => _ReceiptHistoryCard(
              receipt: receipts[index],
              approved: widget.status == 'approved',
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
