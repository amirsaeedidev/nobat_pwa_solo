import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../app/theme/app_palette.dart';
import '../utils/formatters.dart';
import '../../data/models/activity_log.dart';
import '../../data/models/enums.dart';

/// آیکون یکپارچه Hugeicons برای نوع رویدادها.
List<List<dynamic>> activityTypeHugeIcon(ActivityType type) => switch (type) {
      ActivityType.appointmentCreated => HugeIcons.strokeRoundedAppointment01,
      ActivityType.appointmentUpdated => HugeIcons.strokeRoundedCalendarSetting01,
      ActivityType.appointmentCancelled => HugeIcons.strokeRoundedCalendarRemove01,
      ActivityType.appointmentCompleted => HugeIcons.strokeRoundedAppointment02,
      ActivityType.customerRegistered => HugeIcons.strokeRoundedUserAdd01,
      ActivityType.serviceModified => HugeIcons.strokeRoundedScissor,
      ActivityType.employeeAdded => HugeIcons.strokeRoundedAddTeam,
      ActivityType.smsSent => HugeIcons.strokeRoundedMessage01,
      ActivityType.smsFailed => HugeIcons.strokeRoundedMessage01,
      ActivityType.settingsChanged => HugeIcons.strokeRoundedSettings01,
    };

/// یک ردیف از گزارش فعالیت.
class ActivityTile extends StatelessWidget {
  const ActivityTile({
    super.key,
    required this.log,
    this.dense = false,
    this.showActor = true,
  });

  final ActivityLog log;
  final bool dense;
  final bool showActor;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: dense ? 7 : 9),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: dense ? 32 : 36,
            height: dense ? 32 : 36,
            decoration: BoxDecoration(
              color: log.type.color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: log.type.color.withValues(alpha: 0.28)),
            ),
            alignment: Alignment.center,
            child: HugeIcon(
              icon: activityTypeHugeIcon(log.type),
              size: dense ? 15 : 17,
              color: log.type.color,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        log.title,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: dense ? 12 : 12.5,
                          fontWeight: FontWeight.w700,
                          color: pal.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      Fmt.timeAgo(log.createdAt),
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 9.5, color: pal.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  log.description,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: dense ? 10.5 : 11,
                    color: pal.textMuted,
                    height: 1.7,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  Fmt.jalaliDate(log.createdAt) +
                      ' • ' +
                      Fmt.time(log.createdAt.hour, log.createdAt.minute),
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 9, color: pal.textMuted),
                ),
                if (log.idempotencyKey != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'کلید یکتا: ' + log.idempotencyKey!,
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 8.5, color: pal.textMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (log.entityName.isNotEmpty || log.operationType != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Wrap(
                      spacing: 7,
                      runSpacing: 2,
                      children: [
                        if (log.entityName.isNotEmpty)
                          Text(
                            log.entityName.contains('نوبت')
                                ? (log.entityReference?.isNotEmpty == true
                                    ? '${log.entityName} • کد پیگیری: ${log.entityReference}'
                                    : log.entityName)
                                : log.entityName +
                                    (log.entityId.isNotEmpty ? ' • ' + log.entityId : ''),
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: 9, color: pal.textSecondary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        if (log.operationType != null)
                          Text(
                            log.operationLabel,
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: 9, color: pal.textMuted),
                          ),
                        Text(
                          log.isReversible ? 'قابل بازگردانی' : 'غیرقابل بازگردانی',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 9,
                            color: log.isReversible ? pal.info : pal.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (showActor)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      'توسط ' + log.actor,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: pal.textSecondary.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ],
        ),
      ),
    );
  }
}
