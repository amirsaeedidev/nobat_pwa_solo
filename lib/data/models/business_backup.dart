/// فراداده یک نسخه پشتیبان ذخیره‌شده در Supabase.
class BusinessBackup {
  const BusinessBackup({
    required this.id,
    required this.kind,
    required this.sizeBytes,
    required this.createdAt,
  });

  final String id;
  final String kind;
  final int sizeBytes;
  final DateTime createdAt;

  bool get isManual => kind == 'manual';

  String get kindLabel => isManual ? 'دستی' : 'خودکار';

  String get sizeLabel {
    if (sizeBytes < 1024) return '$sizeBytes بایت';
    if (sizeBytes < 1024 * 1024) return '${(sizeBytes / 1024).toStringAsFixed(1)} کیلوبایت';
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} مگابایت';
  }

  factory BusinessBackup.fromJson(Map<String, dynamic> json) => BusinessBackup(
        id: json['id'].toString(),
        kind: json['kind']?.toString() ?? 'auto',
        sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
      );
}
