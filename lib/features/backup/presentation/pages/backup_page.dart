import 'dart:convert';
import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/async_states.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../core/widgets/feedback.dart';
import '../providers/backup_provider.dart';

/// پشتیبان‌گیری خودکار/دستی از داده‌های مجموعه با امکان دانلود JSON.
class BackupPage extends StatelessWidget {
  const BackupPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<BackupProvider>();
    context.select<BackupProvider, Object?>((p) => (p.loading, p.busy, p.lastBackup, p.error, p.progress));
    final pal = context.pal;

    return PageScaffold(
      title: 'پشتیبان‌گیری',
      subtitle: 'نسخه خودکار روزانه و پشتیبان دستی از داده‌ها',
      icon: Icons.backup_rounded,
      showBackButton: true,
      actions: [
        SolidButton(
          label: provider.creating ? 'در حال ساخت…' : 'پشتیبان‌گیری اکنون',
          icon: Icons.cloud_upload_outlined,
          loading: provider.creating,
          onPressed: provider.creating
              ? null
              : () async {
                  try {
                    final backup = await provider.createNow();
                    if (context.mounted && backup != null) {
                      AppToast.show(context, 'نسخه پشتیبان جدید ساخته شد (${backup.sizeLabel})');
                    }
                  } catch (error) {
                    if (context.mounted) {
                      AppToast.showError(context, error, fallback: 'ساخت نسخه پشتیبان ممکن نشد');
                    }
                  }
                },
        ),
      ],
      child: provider.loading
          ? const LoadingState(kind: SkeletonKind.generic)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  child: Row(
                    children: [
                      IconTile(icon: Icons.auto_mode_rounded, color: pal.success, size: 40, radius: 13),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('پشتیبان‌گیری خودکار فعال است',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pal.textPrimary)),
                            Text(
                              'در اولین ورود هر روز، یک نسخه خودکار از خدمات، مشتریان، نوبت‌ها، مالی، پیامک و تنظیمات ساخته می‌شود. تا ۳۰ نسخه اخیر نگهداری می‌شوند.',
                              style: TextStyle(fontSize: 10.5, color: pal.textMuted, height: 1.8),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (provider.error != null)
                  ErrorStateView(
                    kind: AppErrorKind.fetch,
                    description: provider.error,
                    onRetry: provider.load,
                  )
                else if (provider.backups.isEmpty)
                  const EmptyState(
                    title: 'هنوز نسخه پشتیبانی ساخته نشده است',
                    description: 'با دکمه «پشتیبان‌گیری اکنون» اولین نسخه را بسازید.',
                  )
                else
                  for (final backup in provider.backups) ...[
                    AppCard(
                      child: Row(
                        children: [
                          IconTile(
                            icon: backup.isManual ? Icons.backup_rounded : Icons.auto_mode_rounded,
                            color: backup.isManual ? pal.primaryBright : pal.success,
                            size: 36,
                            radius: 12,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${backup.kindLabel} • ${Fmt.jalaliDate(backup.createdAt)}',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: pal.textPrimary),
                                ),
                                Text(
                                  'ساعت ${Fmt.time(backup.createdAt.hour, backup.createdAt.minute)} • ${backup.sizeLabel}',
                                  style: TextStyle(fontSize: 10, color: pal.textMuted),
                                ),
                              ],
                            ),
                          ),
                          CountPill(value: backup.sizeBytes ~/ 1024, icon: Icons.data_object_rounded),
                          const SizedBox(width: 6),
                          SoftButton(
                            label: 'دانلود',
                            icon: Icons.download_rounded,
                            dense: true,
                            onTap: () async {
                              try {
                                final payload = await provider.download(backup.id);
                                final bytes = Uint8List.fromList(
                                  utf8.encode(const JsonEncoder.withIndent('  ').convert(payload)),
                                );
                                await FileSaver.instance.saveFile(
                                  name: 'datetime-backup-${backup.id.substring(0, 8)}',
                                  bytes: bytes,
                                  fileExtension: 'json',
                                  mimeType: MimeType.custom,
                                  customMimeType: 'application/json',
                                );
                                if (context.mounted) AppToast.show(context, 'فایل پشتیبان دانلود شد');
                              } catch (error) {
                                if (context.mounted) {
                                  AppToast.showError(context, error, fallback: 'دانلود نسخه پشتیبان ممکن نشد');
                                }
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
              ],
            ),
    );
  }
}
