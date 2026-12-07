import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';

/// Selection chip used across report filters and PDF column selection.
/// Unselected chips stay neutral grey; selected chips use a solid accent fill
/// without Flutter's default checkmark.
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
            : const Color(0xFFE9EAEE);
    final foreground = selected ? Colors.white : palette.isDark
        ? const Color(0xFFE0E2E7)
        : const Color(0xFF60636B);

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
                    : const Color(0xFFD8DAE0)),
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
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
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
