import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import '../../app/theme/app_palette.dart';
import 'badges.dart';

/// AppBar شیشه‌ای با همان زبان بصری نوار ناوبری پایین.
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
    this.flushTitleRight = false,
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
  final bool flushTitleRight;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final screenWidth = MediaQuery.sizeOf(context).width;

    final brandControls = <Widget>[
      if (onSearch != null)
        _TopBarIconButton(
          icon: HugeIcons.strokeRoundedSearch01,
          tooltip: 'جست‌وجوی سراسری',
          onTap: onSearch,
        ),
      if (onBell != null)
        _TopBarIconButton(
          icon: HugeIcons.strokeRoundedNotification01,
          tooltip: 'اعلان‌ها',
          badge: hasNotification,
          onTap: onBell,
        ),
      if (onProfile != null)
        _TopBarIconButton(
          icon: HugeIcons.strokeRoundedUser,
          tooltip: 'حساب کاربری',
          onTap: onProfile,
        ),
      if (onMenu != null)
        _TopBarIconButton(
          icon: HugeIcons.strokeRoundedMenu01,
          tooltip: 'منو',
          onTap: onMenu,
        ),
    ];

    return LiquidGlassLayer(
      settings: LiquidGlassSettings.ios27Regular(
        brightness: Theme.of(context).brightness,
        tintAmount: 0.28,
      ),
      defaultAppearance: LiquidGlassAppearance.ios27Regular(
        brightness: Theme.of(context).brightness,
      ),
      child: LiquidGlass(
        shape: const LiquidRoundedSuperellipse(borderRadius: 24),
        shadows: const [
          BoxShadow(
            color: Color(0x22000000),
            offset: Offset(0, 5),
            blurRadius: 18,
          ),
        ],
        child: Container(
          decoration: BoxDecoration(
            color: pal.backgroundAlt.withValues(alpha: 0.09),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            borderRadius: BorderRadius.circular(24),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: flushTitleRight
                  ? const EdgeInsets.only(left: 12, right: 4, top: 12, bottom: 12)
                  : const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showLogo)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _DataDateBrandText(
                                fontSize: (screenWidth * 0.07).clamp(22.0, 32.0),
                              ),
                            ),
                          ),
                          if (actions.isNotEmpty)
                            Flexible(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                reverse: true,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: actions.map((action) => _RtlTextAction(child: action)).toList(),
                                ),
                              ),
                            ),
                          ...brandControls,
                        ],
                      ),
                    ),
                  )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Directionality(
                      textDirection: TextDirection.rtl,
                      child: Row(
                        children: [
                          // RTL Row: back control sits at the far right, followed by a small gap and the page title.
                          if (leading != null)
                            SizedBox(
                              width: 40,
                              height: 40,
                              child: Center(child: leading!),
                            ),
                          if (leading != null && title != null)
                            const SizedBox(width: 8),
                          if (title != null)
                            Expanded(
                              child: Align(
                                alignment: centerTitle
                                    ? Alignment.center
                                    : Alignment.centerRight,
                                child: Directionality(
                                  textDirection: TextDirection.rtl,
                                  child: IntrinsicWidth(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                      Text(
                                        title!,
                                        textAlign: TextAlign.right,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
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
                                            textAlign: TextAlign.right,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w500,
                                              color: pal.textMuted,
                                              letterSpacing: 0.2,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else
                            const Spacer(),
                          if (actions.isNotEmpty)
                            Flexible(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                reverse: true,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: actions.map((action) => _RtlTextAction(child: action)).toList(),
                                ),
                              ),
                            ),
                          if (onSearch != null)
                            _TopBarIconButton(
                              icon: HugeIcons.strokeRoundedSearch01,
                              tooltip: 'جست‌وجوی سراسری',
                              onTap: onSearch,
                            ),
                          if (onBell != null)
                            _TopBarIconButton(
                              icon: HugeIcons.strokeRoundedNotification01,
                              tooltip: 'اعلان‌ها',
                              badge: hasNotification,
                              onTap: onBell,
                            ),
                          if (onProfile != null)
                            _TopBarIconButton(
                              icon: HugeIcons.strokeRoundedUser,
                              tooltip: 'حساب کاربری',
                              onTap: onProfile,
                            ),
                          if (onMenu != null)
                            _TopBarIconButton(
                              icon: HugeIcons.strokeRoundedMenu01,
                              tooltip: 'منو',
                              onTap: onMenu,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (bottom != null) ...[
                    const SizedBox(height: 10),
                    _RtlTextAction(child: bottom!),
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

/// متن اقدام‌های سفارشی AppBar در تمام حالت‌ها راست‌چین باقی می‌ماند.
class _RtlTextAction extends StatelessWidget {
  const _RtlTextAction({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          textAlign: TextAlign.right,
          child: child,
        ),
      );
}

/// DataDate همیشه با فونت اختصاصی برند نمایش داده می‌شود.
class _DataDateBrandText extends StatelessWidget {
  const _DataDateBrandText({required this.fontSize});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      label: 'DataDate',
      header: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: RichText(
          textDirection: TextDirection.ltr,
          text: TextSpan(
            children: [
              TextSpan(
                text: 'Data',
                style: TextStyle(
                  fontFamily: 'CatzRegular',
                  fontSize: fontSize,
                  fontWeight: FontWeight.w400,
                  color: pal.textPrimary,
                  letterSpacing: 0.1,
                ),
              ),
              TextSpan(
                text: 'Date',
                style: TextStyle(
                  fontFamily: 'CatzRegular',
                  fontSize: fontSize,
                  fontWeight: FontWeight.w400,
                  color: pal.primaryBright,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// کنترل آیکونی AppBar؛ بدون قاب دایره‌ای و با اندازه ثابت.
class _TopBarIconButton extends StatelessWidget {
  const _TopBarIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.badge = false,
  });

  final List<List<dynamic>> icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      button: true,
      label: tooltip,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                HugeIcon(
                  icon: icon,
                  size: 22,
                  color: pal.textPrimary,
                ),
                if (badge)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: pal.primaryBright,
                        shape: BoxShape.circle,
                        border: Border.all(color: pal.backgroundAlt, width: 1),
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
      textDirection: TextDirection.rtl,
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
          child: Align(
            alignment: Alignment.centerRight,
            child: IntrinsicWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
              Text(title, textAlign: TextAlign.right, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: pal.textPrimary)),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(subtitle!, textAlign: TextAlign.right, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: pal.textMuted)),
                ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    final actionRow = Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        textAlign: TextAlign.right,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: actions
              .map((action) => _RtlTextAction(child: action))
              .toList(),
        ),
      ),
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
