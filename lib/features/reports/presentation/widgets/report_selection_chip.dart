import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';

/// Selection chip used across report filters and PDF column selection.
/// Light-theme filters use a soft tint and strong black text; selected chips
/// use a subtle theme fill without Flutter's default checkmark.
class ReportSelectionChip extends StatelessWidget {
  const ReportSelectionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.selectedColor,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final List<List<dynamic>>? icon;
  final Color? selectedColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.pal;
    final accent = selectedColor ?? palette.primaryBright;
    final background = selected
        ? accent
        : palette.isDark
            ? const Color(0xFF34363B)
            : accent.withValues(alpha: 0.10);
    final foreground = selected ? (palette.isDark ? Colors.white : const Color(0xFF17131D)) : palette.isDark
        ? const Color(0xFFE0E2E7)
        : const Color(0xFF000000);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: AnimatedContainer(
            duration: AppDurations.fast,
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: selected ? accent : (palette.isDark
                    ? const Color(0xFF4A4D54)
                    : const Color(0xFFDDD2F5)),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  HugeIcon(icon: icon!, size: 16, color: foreground),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
