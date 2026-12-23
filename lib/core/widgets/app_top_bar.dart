import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:lottie/lottie.dart';

import '../../app/theme/app_palette.dart';
import 'app_buttons.dart';
import 'badges.dart';

/// نوار بالای صفحه؛ دو حالت: لوگوی DateTime و عنوان ساده.
class AppTopBar extends StatelessWidget {
  const AppTopBar({
    super.key,
    this.title,
    this.subtitle,
    this.showLogo = false,
    this.onClose,
    this.onBell,
    this.onSearch,
    this.onProfile,
    this.hasNotification = true,
    this.leading,
    this.actions = const [],
    this.onMenu,
    this.centerTitle = false,
    this.bottom,
  });

  final String? title;
  final String? subtitle;
  final bool showLogo;
  final VoidCallback? onClose;
  final VoidCallback? onBell;
  final VoidCallback? onSearch;
  final VoidCallback? onProfile;
  final bool hasNotification;
  final Widget? leading;
  final List<Widget> actions;
  final VoidCallback? onMenu;
  final bool centerTitle;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final compactLogoHeader = screenWidth < 620;
    final narrowHeader = screenWidth < 360;
    // The dashboard can remain mounted under pushed routes; stop its logo ticker off-route.
    final routeIsCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    // Keep the full 3:1 artwork ratio and use almost the whole phone width.
    final brandWidth = (screenWidth - 16).clamp(0.0, 344.0).toDouble();
    final brandHeight = brandWidth / 3.0;
    final brandControls = <Widget>[
      if (onSearch != null && !narrowHeader)
        HugeIconCircleButton(
          icon: HugeIcons.strokeRoundedSearch01,
          size: 40,
          iconSize: 5,
          tooltip: 'جست‌وجوی سراسری',
          onTap: onSearch,
          borderless: true,
        ),
      if (onBell != null) ...[
        CircleIconButton(
          icon: Icons.notifications_none_rounded,
          size: 40,
          badge: hasNotification,
          onTap: onBell,
        ),
        const SizedBox(width: 8),
      ],
      if (onProfile != null)
        GestureDetector(
          onTap: onProfile,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: pal.surfaceAlt,
              border: Border.all(color: pal.borderStrong),
            ),
            child: Icon(
              Icons.person_outline_rounded,
              size: 20,
              color: pal.textSecondary,
            ),
          ),
        ),
    ];
    return LiquidGlassLayer(
      settings: LiquidGlassSettings.ios27Regular(
        brightness: Theme.of(context).brightness,
        tintAmount: 0.46,
      ),
      defaultAppearance: LiquidGlassAppearance.ios27Regular(
        brightness: Theme.of(context).brightness,
      ),
      child: LiquidGlass(
        shape: const LiquidRoundedSuperellipse(borderRadius: 22),
        shadows: const [
          BoxShadow(
            color: Color(0x18000000),
            offset: Offset(0, 5),
            blurRadius: 18,
          ),
        ],
        child: Container(
          decoration: BoxDecoration(
            color: pal.backgroundAlt.withValues(alpha: 0.055),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            borderRadius: BorderRadius.circular(22),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                showLogo ? 4 : (narrowHeader ? 12 : 14),
                showLogo ? 4 : 8,
                showLogo ? 12 : (narrowHeader ? 12 : 14),
                showLogo ? 6 : 10,
              ),
              child: Column(
                children: [
                  if (showLogo)
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _DataDateBrandAnimation(
                                isActive: routeIsCurrent,
                                width: brandWidth,
                                height: brandHeight,
                              ),
                              if (!compactLogoHeader && actions.isNotEmpty)
                                Expanded(
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    reverse: true,
                                    padding: const EdgeInsetsDirectional.only(
                                      start: 8,
                                      end: 8,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: actions,
                                    ),
                                  ),
                                )
                              else
                                const Spacer(),
                              if (!compactLogoHeader) ...brandControls,
                            ],
                          ),
                          if (compactLogoHeader && brandControls.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: brandControls,
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  else
                    Row(
                      children: [
                        if (onMenu != null) ...[
                          CircleIconButton(
                              icon: Icons.menu_rounded, size: 40, onTap: onMenu),
                          const SizedBox(width: 10),
                        ],
                        if (leading != null) ...[
                          leading!,
                          const SizedBox(width: 10),
                        ],
                        if (title != null)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: centerTitle
                                  ? CrossAxisAlignment.center
                                  : CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title!,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: pal.textPrimary,
                                  ),
                                ),
                                if (subtitle != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      subtitle!,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w500,
                                        color: pal.textMuted,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          )
                        else
                          const Spacer(),
                        ...actions,
                        if (actions.isNotEmpty) const SizedBox(width: 8),
                        if (onSearch != null) ...[
                          HugeIconCircleButton(
                              icon: HugeIcons.strokeRoundedSearch01,
                              size: 40,
                              iconSize: 5,
                              tooltip: 'جست‌وجوی سراسری',
                              onTap: onSearch,
                              borderless: true),
                        ],
                        if (onBell != null) ...[
                          CircleIconButton(
                            icon: Icons.notifications_none_rounded,
                            size: 40,
                            badge: hasNotification,
                            onTap: onBell,
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (onProfile != null)
                          GestureDetector(
                            onTap: onProfile,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: pal.surfaceAlt,
                                border: Border.all(color: pal.borderStrong),
                              ),
                              child: Icon(Icons.person_outline_rounded,
                                  size: 20, color: pal.textSecondary),
                            ),
                          ),
                      ],
                    ),
                  if (bottom != null) ...[
                    const SizedBox(height: 10),
                    bottom!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Animated DataDate branding, active only while the dashboard route is visible.
class _DataDateBrandAnimation extends StatelessWidget {
  const _DataDateBrandAnimation({
    required this.isActive,
    required this.width,
    required this.height,
  });

  final bool isActive;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      label: 'DataDate',
      header: true,
      child: TickerMode(
        enabled: isActive,
        child: SizedBox(
          width: width,
          height: height,
          child: Lottie.asset(
            'assets/DataDate_liquid_glass (2).json',
            fit: BoxFit.contain,
            repeat: true,
            animate: isActive,
            addRepaintBoundary: true,
            errorBuilder: (context, error, stackTrace) {
              debugPrint('[DateTime][TopBar] DataDate Lottie failed: $error');
              return Align(
                alignment: Alignment.centerLeft,
                child: RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: 'Data',
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                          color: pal.textPrimary,
                        ),
                      ),
                      TextSpan(
                        text: 'Date',
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                          color: pal.primaryBright,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// سربرگ صفحه در حالت دسکتاپ/تبلت (عنوان بزرگ + توضیح + اقدامات).
class DesktopPageHeader extends StatelessWidget {
  const DesktopPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.icon,
    this.hugeIcon,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final IconData? icon;
  final List<List<dynamic>>? hugeIcon;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final heading = Row(
      children: [
        if (hugeIcon != null || icon != null) ...[
          if (hugeIcon != null)
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: pal.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: pal.primary.withValues(alpha: 0.18)),
              ),
              alignment: Alignment.center,
              child: HugeIcon(icon: hugeIcon!, color: pal.primaryBright, size: 22),
            )
          else
            IconTile(icon: icon!, color: pal.primaryBright, size: 42),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: pal.textPrimary)),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: pal.textMuted)),
                ),
            ],
          ),
        ),
      ],
    );
    final actionRow = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading,
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 12),
                actionRow,
              ],
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: heading),
            if (actions.isNotEmpty) ...[
              const SizedBox(width: 12),
              actionRow,
            ],
          ],
        );
      },
    );
  }
}
