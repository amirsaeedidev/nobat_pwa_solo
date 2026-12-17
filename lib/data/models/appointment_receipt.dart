import 'appointment.dart';

/// رسید پرداخت ارسال‌شده از فرم رزرو عمومی؛ فایل در Storage خصوصی نگهداری می‌شود.
class AppointmentReceipt {
  const AppointmentReceipt({
    required this.id,
    required this.appointment,
    required this.storagePath,
    required this.imageUrl,
    required this.mimeType,
    required this.fileSizeBytes,
    required this.submittedAt,
    this.status = 'pending',
    this.rejectionReason,
  });

  final String id;
  final Appointment appointment;
  final String storagePath;
  final String imageUrl;
  final String mimeType;
  final int fileSizeBytes;
  final DateTime submittedAt;
  final String status;
  final String? rejectionReason;
}
