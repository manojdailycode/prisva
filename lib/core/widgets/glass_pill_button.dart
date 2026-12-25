import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_surface.dart';

/// Tactile Liquid Glass pill CTA with >= 48dp touch target and 110ms spring press.
class GlassPillButton extends StatefulWidget {
  const GlassPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.isPrimary = false,
    this.minHeight = 48.0,
    this.horizontalPadding = 20.0,
    this.semanticsLabel,
    this.onDarkMedia = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool isPrimary;
  final double minHeight;
  final double horizontalPadding;
  final String? semanticsLabel;
  final bool onDarkMedia;

  @override
  State<GlassPillButton> createState() => _GlassPillButtonState();
}

class _GlassPillButtonState extends State<GlassPillButton> {
  bool _pressed = false;

  void _handleTap() {
    HapticFeedback.lightImpact();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final fg = widget.isPrimary
        ? tokens.onAccent
        : (widget.onDarkMedia ? tokens.heroTextPrimary : tokens.textPrimary);

    return Semantics(
      button: true,
      label: widget.semanticsLabel ?? widget.label,
      excludeSemantics: widget.semanticsLabel != null,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: _handleTap,
        child: AnimatedScale(
          scale: _pressed && !MediaQuery.disableAnimationsOf(context)
              ? 0.95
              : 1.0,
          duration: PrisvaMotion.resolveDuration(
            context,
            PrisvaMotion.tapFeedback,
          ),
          curve: PrisvaMotion.standardCurve,
          child: widget.isPrimary
              ? Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.lerp(
                          tokens.accentPrimary,
                          Colors.white,
                          tokens.isDark ? 0.14 : 0.18,
                        )!,
                        tokens.accentPrimary,
                        Color.lerp(
                          tokens.accentPrimary,
                          Colors.black,
                          tokens.isDark ? 0.12 : 0.08,
                        )!,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(tokens.radiusPill),
                    border: Border.all(
                      color: Colors.white.withValues(
                        alpha: tokens.isDark ? 0.22 : 0.34,
                      ),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.accentPrimary.withValues(
                          alpha: tokens.isDark ? 0.32 : 0.24,
                        ),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.horizontalPadding,
                    vertical: 12,
                  ),
                  child: _PillButtonBody(
                    label: widget.label,
                    icon: widget.icon,
                    fg: fg,
                    minHeight: widget.minHeight,
                  ),
                )
              : GlassSurface(
                  style: GlassStyle.frosted,
                  keepGlassChrome: true,
                  onDarkMedia: widget.onDarkMedia,
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.horizontalPadding,
                    vertical: 12,
                  ),
                  child: _PillButtonBody(
                    label: widget.label,
                    icon: widget.icon,
                    fg: fg,
                    minHeight: widget.minHeight,
                  ),
                ),
        ),
      ),
    );
  }
}

class _PillButtonBody extends StatelessWidget {
  const _PillButtonBody({
    required this.label,
    required this.icon,
    required this.fg,
    required this.minHeight,
  });

  final String label;
  final IconData? icon;
  final Color fg;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: (minHeight - 24).clamp(16.0, 48.0),
      ),
      child: MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: PrisvaLayout.clampedChromeTextScaler(context)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: fg),
                SizedBox(width: tokens.gutterSm),
              ],
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: tokens.titleCard.copyWith(
                  color: fg,
                  letterSpacing: -0.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Circular >= 48dp frosted glass icon button.
class GlassCircleButton extends StatefulWidget {
  const GlassCircleButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.size = 48.0,
    this.showBadgeDot = false,
    this.iconColor,
    this.fillColor,
    this.onDarkMedia = false,
    this.crystalClear = false,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;
  final double size;
  final bool showBadgeDot;
  final Color? iconColor;
  final Color? fillColor;
  final bool onDarkMedia;
  final bool crystalClear;

  @override
  State<GlassCircleButton> createState() => _GlassCircleButtonState();
}

class _GlassCircleButtonState extends State<GlassCircleButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed && !MediaQuery.disableAnimationsOf(context)
              ? 0.92
              : 1.0,
          duration: PrisvaMotion.resolveDuration(
            context,
            PrisvaMotion.tapFeedback,
          ),
          curve: PrisvaMotion.standardCurve,
          child: SizedBox(
            width: widget.size < 48 ? 48 : widget.size,
            height: widget.size < 48 ? 48 : widget.size,
            child: Center(
              child: GlassSurface(
                width: widget.size,
                height: widget.size,
                style: widget.fillColor != null
                    ? GlassStyle.solid
                    : (widget.crystalClear
                          ? GlassStyle.crystal
                          : GlassStyle.clear),
                keepGlassChrome: widget.fillColor == null,
                onDarkMedia:
                    !widget.crystalClear &&
                    widget.fillColor == null &&
                    widget.onDarkMedia,
                fillColor: widget.fillColor,
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      widget.icon,
                      size: 20,
                      color:
                          widget.iconColor ??
                          (widget.onDarkMedia && !widget.crystalClear
                              ? tokens.heroTextPrimary
                              : tokens.textPrimary),
                      shadows: widget.crystalClear
                          ? [
                              Shadow(
                                color:
                                    (tokens.isDark
                                            ? Colors.black
                                            : Colors.white)
                                        .withValues(alpha: 0.55),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                    if (widget.showBadgeDot)
                      Positioned(
                        top: 10,
                        right: 10,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: tokens.accentPrimary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: widget.onDarkMedia
                                  ? tokens.heroTextPrimary
                                  : tokens.canvas,
                              width: 1.5,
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
      ),
    );
  }
}

/// Apple iOS 26 style unified refractive Liquid Glass capsule grouping
/// top-right Search (optional), Notification (with unread dot), and Profile actions.
class PrisvaGlassActionCluster extends StatelessWidget {
  const PrisvaGlassActionCluster({
    super.key,
    required this.onNotificationsTap,
    required this.onProfileTap,
    this.showUnreadDot = false,
    this.onSearchTap,
    this.searchIcon = CupertinoIcons.search,
    this.searchSemanticLabel = 'Universal search',
  });

  final VoidCallback onNotificationsTap;
  final VoidCallback onProfileTap;
  final bool showUnreadDot;
  final VoidCallback? onSearchTap;
  final IconData searchIcon;
  final String searchSemanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GlassSurface(
      style: GlassStyle.crystal,
      keepGlassChrome: true,
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onSearchTap != null)
            _ClusterIconSlot(
              icon: searchIcon,
              semanticLabel: searchSemanticLabel,
              onTap: onSearchTap!,
            ),
          _ClusterIconSlot(
            icon: CupertinoIcons.bell,
            semanticLabel: 'Release notifications',
            showBadgeDot: showUnreadDot,
            onTap: onNotificationsTap,
          ),
          _ClusterIconSlot(
            icon: CupertinoIcons.person,
            semanticLabel: 'Profile and settings',
            onTap: onProfileTap,
          ),
        ],
      ),
    );
  }
}

class _ClusterIconSlot extends StatelessWidget {
  const _ClusterIconSlot({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.showBadgeDot = false,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;
  final bool showBadgeDot;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkResponse(
        radius: 22,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          width: 42,
          height: 44,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                icon,
                size: 20,
                color: tokens.textPrimary,
                shadows: [
                  Shadow(
                    color: (tokens.isDark ? Colors.black : Colors.white)
                        .withValues(alpha: 0.45),
                    blurRadius: 6,
                  ),
                ],
              ),
              if (showBadgeDot)
                Positioned(
                  top: 10,
                  right: 9,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: tokens.accentPrimary,
                      shape: BoxShape.circle,
                      border: Border.all(color: tokens.canvas, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
