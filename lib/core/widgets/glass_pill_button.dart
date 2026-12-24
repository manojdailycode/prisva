import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';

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
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool isPrimary;
  final double minHeight;
  final double horizontalPadding;
  final String? semanticsLabel;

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
    final fg = widget.isPrimary ? tokens.onAccent : tokens.textPrimary;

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
          child: GlassContainer(
            blurSigma: widget.isPrimary ? 0 : 20,
            fillColor: widget.isPrimary
                ? tokens.accentPrimary
                : tokens.glassFill,
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            padding: EdgeInsets.symmetric(
              horizontal: widget.horizontalPadding,
              vertical: 12,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: widget.minHeight - 24),
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: PrisvaLayout.clampedChromeTextScaler(context),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.icon != null) ...[
                        Icon(widget.icon, size: 20, color: fg),
                        SizedBox(width: tokens.gutterSm),
                      ],
                      Text(
                        widget.label,
                        maxLines: 1,
                        softWrap: false,
                        style: tokens.titleCard.copyWith(color: fg),
                      ),
                    ],
                  ),
                ),
              ),
            ),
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
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;
  final double size;
  final bool showBadgeDot;
  final Color? iconColor;
  final Color? fillColor;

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
              child: GlassContainer(
                width: widget.size,
                height: widget.size,
                fillColor: widget.fillColor,
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      widget.icon,
                      size: 20,
                      color: widget.iconColor ?? tokens.textPrimary,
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
                              color: tokens.canvas,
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
