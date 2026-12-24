import 'package:flutter/material.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../data/models/appointment.dart';

/// کارت نوبت مطابق تصویر مرجع پیشخوان:
/// [چیپ ساعت] در راست، نام و خدمت در میانه، برچسب وضعیت و تاریخ در چپ.
class AppointmentTile extends StatelessWidget {
  const AppointmentTile({
    super.key,
    required this.appointment,
    this.onTap,
    this.onCustomerTap,
    this.dense = false,
    this.liquidGlass = false,
    this.showReference = false,
    this.receiptImageUrl,
  });

  final Appointment appointment;
  final VoidCallback? onTap;
  final VoidCallback? onCustomerTap;
  final bool dense;
  final bool liquidGlass;
  final bool showReference;
  final String? receiptImageUrl;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final accents = [pal.primaryBright, pal.success, pal.purple];
    final accent = accents[appointment.serviceIds.isEmpty ? appointment.id.hashCode.abs() % accents.length : appointment.serviceIds.first.hashCode.abs() % accents.length];

    final card = AppCard(
      color: liquidGlass ? Colors.transparent : null,
      borderColor: liquidGlass ? pal.border.withValues(alpha: 0.52) : null,
      onTap: onTap,
      padding: EdgeInsets.fromLTRB(dense ? 10 : 12, dense ? 10 : 13, dense ? 10 : 14, dense ? 10 : 13),
      accentColor: accent,
      accentWidth: 4,
      radius: AppRadius.lg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: onCustomerTap,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 1),
                  child: Text(
                    appointment.customerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: dense ? 13 : 14,
                      fontWeight: FontWeight.w700,
                      color: onCustomerTap == null ? pal.textPrimary : pal.primaryBright,
                      height: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(_serviceIcon(appointment.serviceName), size: 12, color: pal.textMuted),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      appointment.serviceName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: dense ? 10.5 : 11.5, color: pal.textSecondary),
                    ),
                  ),
                ],
              ),
              if (showReference) ...[
                const SizedBox(height: 2),
                Text('کد پیگیری: ${FaNum.convert(appointment.reference)}',
                  style: TextStyle(fontSize: 10, color: pal.textMuted)),
              ],
            ],
          );
          final receipt = _ReceiptOrAdmin(
            isAdmin: appointment.bookingSource == 'admin',
            imageUrl: receiptImageUrl,
          );
          final statusAndDate = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              StatusBadge.appointment(appointment.status, dense: true),
              if (appointment.createdAt != null) ...[
                const SizedBox(height: 5),
                Text(
                  'ثبت: ${_appointmentCreatedAtLabel(appointment.createdAt!)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: pal.textSecondary, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          );

          // On narrow phones, move status/date to a second row instead of
          // squeezing the customer, service, receipt and time into one line.
          if (constraints.maxWidth < 430) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _TimeChip(time: Fmt.time(appointment.startAt.hour, appointment.startAt.minute), accent: accent, dense: dense),
                    const SizedBox(width: 10),
                    Expanded(child: details),
                    const SizedBox(width: 8),
                    receipt,
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: statusAndDate,
                ),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _TimeChip(time: Fmt.time(appointment.startAt.hour, appointment.startAt.minute), accent: accent, dense: dense),
              const SizedBox(width: 10),
              Expanded(child: details),
              const SizedBox(width: 8),
              receipt,
              const SizedBox(width: 8),
              statusAndDate,
            ],
          );
        },
      ),
    );

    if (!liquidGlass) return card;

    final brightness = Theme.of(context).brightness;
    return LiquidGlassLayer(
      settings: LiquidGlassSettings.ios27Regular(brightness: brightness, tintAmount: 0.10),
      defaultAppearance: LiquidGlassAppearance.ios27Regular(brightness: brightness),
      child: LiquidGlass(
        shape: const LiquidRoundedSuperellipse(borderRadius: AppRadius.lg),
        child: card,
      ),
    );
  }

  IconData _serviceIcon(String service) {
    if (service.contains('ناخن') || service.contains('ژلیش') || service.contains('ترمیم')) return Icons.back_hand_rounded;
    if (service.contains('پوست') || service.contains('ماساژ')) return Icons.water_drop_rounded;
    if (service.contains('مو') || service.contains('کراتین') || service.contains('رنگ')) return Icons.content_cut_rounded;
    return Icons.spa_rounded;
  }
}

class AdminConfirmationTag extends StatelessWidget {
  const AdminConfirmationTag({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final borderColor = Color.lerp(pal.success, Colors.green.shade900, 0.32)!;
    return Container(
      width: compact ? null : 70,
      constraints: BoxConstraints(minHeight: compact ? 27 : 48),
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 8,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color.lerp(pal.success, Colors.white, 0.12)!,
            Color.lerp(pal.success, Colors.green.shade900, 0.28)!,
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(compact ? 14 : 18),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: pal.success.withValues(alpha: 0.16),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        compact ? 'تأیید ادمین' : 'تأیید\nادمین',
        maxLines: compact ? 1 : 2,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontSize: compact ? 10.5 : 13,
          height: 1.25,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ReceiptOrAdmin extends StatelessWidget {
  const _ReceiptOrAdmin({required this.isAdmin, this.imageUrl});

  final bool isAdmin;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    if (isAdmin) return const AdminConfirmationTag();
    if (imageUrl == null || imageUrl!.isEmpty) {
      return const SizedBox(width: 70, height: 48);
    }
    return GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4,
              child: Image.network(imageUrl!, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: SizedBox(
          width: 70,
          height: 48,
          child: Image.network(
            imageUrl!,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              color: pal.surfaceAlt,
              alignment: Alignment.center,
              child: Icon(Icons.receipt_long_rounded, color: pal.textMuted, size: 20),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimeChip extends StatelessWidget {
  const _TimeChip({required this.time, required this.accent, this.dense = false});

  final String time;
  final Color accent;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: dense ? 50 : 58,
      height: dense ? 40 : 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [accent.withValues(alpha: 0.55), accent.withValues(alpha: 0.22)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(dense ? 11 : 14),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Text(
        time,
        style: TextStyle(
          fontSize: dense ? 11.5 : 13,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

String _appointmentCreatedAtLabel(DateTime value) {
  final local = value.toLocal();
  final date = JalaliDate.fromDateTime(local).long;
  final time = Fmt.time(local.hour, local.minute);
  return '$date، $time';
}

/// ردیف فشرده نوبت برای استفاده در تقویم و پروفایل مشتری.
class CompactAppointmentRow extends StatelessWidget {
  const CompactAppointmentRow({
    super.key,
    required this.appointment,
    this.onTap,
    this.showDate = false,
    this.receiptImageUrl,
    this.onReceiptApprove,
    this.onReceiptReject,
    this.trailing,
  });

  final Appointment appointment;
  final VoidCallback? onTap;
  final bool showDate;
  final String? receiptImageUrl;
  final VoidCallback? onReceiptApprove;
  final VoidCallback? onReceiptReject;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: pal.surfaceAlt,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: pal.border),
        ),
        child: Row(
          children: [
            Icon(appointment.status.icon, size: 16, color: appointment.status.color),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    appointment.customerName,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pal.textPrimary),
                  ),
                  Text(
                    appointment.serviceName,
                    style: TextStyle(fontSize: 10.5, color: pal.textMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  Fmt.time(appointment.startAt.hour, appointment.startAt.minute),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: pal.textPrimary),
                ),
                if (showDate)
                  Text(
                    JalaliDate.fromDateTime(appointment.startAt).short,
                    style: TextStyle(fontSize: 9.5, color: pal.textMuted),
                  ),
              ],
            ),
            if (receiptImageUrl != null && receiptImageUrl!.isNotEmpty) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onLongPress: () => showDialog<void>(
                  context: context,
                  builder: (dialogContext) => Dialog(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: InteractiveViewer(
                        minScale: 0.8,
                        maxScale: 4,
                        child: Image.network(receiptImageUrl!, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: SizedBox(
                    width: 48,
                    height: 42,
                    child: Image.network(
                      receiptImageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, size: 18),
                    ),
                  ),
                ),
              ),
            ],
            if (onReceiptApprove != null || onReceiptReject != null) ...[
              const SizedBox(width: 4),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onReceiptApprove != null)
                    IconButton(
                      tooltip: 'تأیید رسید',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(width: 26, height: 26),
                      padding: EdgeInsets.zero,
                      onPressed: onReceiptApprove,
                      icon: Icon(Icons.check_circle_rounded, size: 15, color: context.pal.success),
                    ),
                  if (onReceiptReject != null)
                    IconButton(
                      tooltip: 'رد رسید',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(width: 26, height: 26),
                      padding: EdgeInsets.zero,
                      onPressed: onReceiptReject,
                      icon: Icon(Icons.cancel_rounded, size: 15, color: context.pal.danger),
                    ),
                ],
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 6), trailing!],
          ],
        ),
      ),
    );
  }
}
