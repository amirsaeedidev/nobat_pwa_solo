import 'package:flutter/material.dart';
import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../data/models/appointment_receipt.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../core/widgets/feedback.dart';
import '../providers/appointments_provider.dart';

/// صندوق بازبینی رسیدهایی که از فرم رزرو عمومی ارسال شده‌اند.
class AppointmentReceiptReviewSection extends StatelessWidget {
  const AppointmentReceiptReviewSection({
    super.key,
    required this.provider,
    required this.canApprove,
    required this.canReject,
  });

  final AppointmentsProvider provider;
  final bool canApprove;
  final bool canReject;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long_rounded, color: pal.primaryBright, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: SectionHeader(
                  title: 'رسیدهای دریافتی',
                  subtitle: 'رسید رزروهای آنلاین را بررسی و تأیید یا رد کنید',
                ),
              ),
              IconButton(
                tooltip: 'به‌روزرسانی رسیدها',
                visualDensity: VisualDensity.compact,
                onPressed: provider.receiptsLoading ? null : provider.refreshReceipts,
                icon: Icon(Icons.refresh_rounded, size: 19, color: pal.primaryBright),
              ),
              CountPill(value: provider.pendingReceipts.length, icon: Icons.receipt_rounded),
            ],
          ),
          const SizedBox(height: 10),
          if (provider.receiptsLoading && provider.pendingReceipts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (provider.receiptLoadNotice != null && provider.pendingReceipts.isEmpty)
            Column(
              children: [
                Text(
                  provider.receiptLoadNotice!,
                  style: TextStyle(fontSize: 11, color: pal.danger),
                  textAlign: TextAlign.center,
                ),
                TextButton.icon(
                  onPressed: provider.refreshReceipts,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('تلاش مجدد'),
                ),
              ],
            )
          else if (provider.pendingReceipts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'رسید جدیدی برای بررسی وجود ندارد.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: pal.textMuted),
              ),
            )
          else
            for (final receipt in provider.pendingReceipts) ...[
              AppointmentReceiptReviewCard(
                receipt: receipt,
                provider: provider,
                canApprove: canApprove,
                canReject: canReject,
              ),
              if (receipt != provider.pendingReceipts.last) const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class AppointmentReceiptReviewCard extends StatelessWidget {
  const AppointmentReceiptReviewCard({
    required this.receipt,
    required this.provider,
    required this.canApprove,
    required this.canReject,
  });

  final AppointmentReceipt receipt;
  final AppointmentsProvider provider;
  final bool canApprove;
  final bool canReject;

  String _dateTime(DateTime value) {
    final local = value.toLocal();
    return '${JalaliDate.fromDateTime(local).long} · ${Fmt.time(local.hour, local.minute)}';
  }

  Future<void> _review(BuildContext context, {required bool approved}) async {
    String? rejectionReason;
    if (approved) {
      final confirm = await showConfirmDialog(
        context,
        title: 'تأیید رسید پرداخت',
        message: 'رسید تأیید می‌شود؛ وضعیت نوبت جداگانه در سامانه ثبت خواهد شد.',
        confirmLabel: 'تأیید رسید',
        icon: Icons.verified_rounded,
      );
      if (!confirm || !context.mounted) return;
    } else {
      final controller = TextEditingController();
      rejectionReason = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('رد رسید پرداخت'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'علت رد رسید (اجباری)',
              hintText: 'مثلاً مبلغ واریزی با پیش‌پرداخت مطابقت ندارد.',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
            FilledButton(
              onPressed: () {
                final reason = controller.text.trim();
                if (reason.isNotEmpty) Navigator.pop(dialogContext, reason);
              },
              child: const Text('ثبت رد رسید'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (rejectionReason == null || rejectionReason!.trim().isEmpty || !context.mounted) return;
    }
    try {
      await provider.reviewReceipt(receipt.id, approved: approved, rejectionReason: rejectionReason);
      if (context.mounted) {
        AppToast.show(context, approved ? 'رسید تأیید شد.' : 'رسید با ثبت علت رد شد.');
      }
    } catch (error) {
      if (context.mounted) AppToast.showError(context, error, fallback: 'بررسی رسید انجام نشد.');
    }
  }

  void _showFullImage(BuildContext context) {
    final pal = context.pal;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: pal.surface,
        insetPadding: const EdgeInsets.all(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('نمایش رسید پرداخت', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800))),
                  IconButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Flexible(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4,
                  child: Image.network(
                    receipt.imageUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Center(child: Text('نمایش تصویر رسید ممکن نیست.')),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final appointment = receipt.appointment;
    final submittedAt = receipt.submittedAt;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: pal.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: pal.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appointment.customerName,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: pal.textPrimary),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${appointment.serviceName} · ${Fmt.money(appointment.price)}',
                      style: TextStyle(fontSize: 10.5, color: pal.textSecondary),
                    ),
                  ],
                ),
              ),
              StatusBadge(label: 'در انتظار بررسی', color: pal.warning, dense: true),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            'زمان نوبت: ${appointment.jalali.long} · ${Fmt.time(appointment.startAt.hour, appointment.startAt.minute)}',
            style: TextStyle(fontSize: 10, color: pal.textMuted),
          ),
          Text(
            'زمان دریافت رسید: ${_dateTime(submittedAt)}',
            style: TextStyle(fontSize: 10, color: pal.textMuted),
          ),
          const SizedBox(height: 10),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: GestureDetector(
                onTap: () => _showFullImage(context),
                child: Container(
                  width: double.infinity,
                  height: 260,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: pal.surface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: pal.borderStrong),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        receipt.imageUrl,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.broken_image_outlined, color: pal.textMuted, size: 28),
                              const SizedBox(height: 4),
                              Text('تصویر رسید بارگذاری نشد', style: TextStyle(fontSize: 10, color: pal.textMuted)),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.58),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.touch_app_rounded, color: Colors.white, size: 12),
                                SizedBox(width: 4),
                                Text('برای مشاهده کامل لمس کنید', style: TextStyle(fontSize: 9, color: Colors.white)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (canApprove)
                Expanded(
                  child: FilledButton.icon(
                    onPressed: provider.busy ? null : () => _review(context, approved: true),
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
                    label: const Text('تأیید'),
                    style: FilledButton.styleFrom(
                      backgroundColor: pal.success,
                      minimumSize: const Size.fromHeight(42),
                    ),
                  ),
                ),
              if (canApprove && canReject) const SizedBox(width: 8),
              if (canReject)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: provider.busy ? null : () => _review(context, approved: false),
                    icon: const Icon(Icons.close_rounded, size: 17),
                    label: const Text('رد رسید'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: pal.danger,
                      side: BorderSide(color: pal.danger.withValues(alpha: 0.55)),
                      minimumSize: const Size.fromHeight(42),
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
