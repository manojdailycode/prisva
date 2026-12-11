import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';

/// Apple Liquid Glass optical prism loader showcasing Prisva's brand mark
/// instead of generic spinners or blank grey card boxes.
class PrisvaBrandedLoader extends StatefulWidget {
  const PrisvaBrandedLoader({
    super.key,
    this.title = 'Loading Live Catalog',
    this.subtitle,
  }) : inline = false;

  const PrisvaBrandedLoader.inline({
    super.key,
    required String label,
    this.subtitle,
  }) : title = label,
       inline = true;

  final String title;
  final String? subtitle;
  final bool inline;

  @override
  State<PrisvaBrandedLoader> createState() => _PrisvaBrandedLoaderState();
}

class _PrisvaBrandedLoaderState extends State<PrisvaBrandedLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulse;
  bool _animating = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _pulse = Tween<double>(
      begin: 0.94,
      end: 1.04,
    ).chain(CurveTween(curve: Curves.easeInOutSine)).animate(_controller);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    if (!disableMotion && !_animating) {
      _animating = true;
      _controller.repeat(reverse: true);
    } else if (disableMotion && _animating) {
      _animating = false;
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    if (widget.inline) {
      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.gutterMd,
          vertical: tokens.gutterSm + 2,
        ),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(tokens.radiusCard),
          border: Border.all(color: tokens.borderHairline),
        ),
        child: Row(
          children: [
            ScaleTransition(
              scale: _pulse,
              child: Container(
                width: 30,
                height: 30,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: tokens.surfaceElevated,
                  borderRadius: BorderRadius.circular(tokens.radiusSm),
                  border: Border.all(
                    color: tokens.accentPrimary.withValues(alpha: 0.45),
                  ),
                ),
                child: Image.asset(
                  'assets/icon/icon_foreground.png',
                  fit: BoxFit.contain,
                ),
              ),
            ),
            SizedBox(width: tokens.gutterMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (widget.subtitle != null && widget.subtitle!.isNotEmpty)
                    Text(
                      widget.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.badgeMicro.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Padding(
        padding: EdgeInsets.all(tokens.gutterXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _pulse,
              builder: (context, child) {
                final t = _controller.value;
                return Transform.scale(
                  scale: _pulse.value,
                  child: Container(
                    width: 78,
                    height: 78,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: tokens.surfaceElevated,
                      borderRadius: BorderRadius.circular(tokens.radiusHero),
                      border: Border.all(
                        color: Color.lerp(
                          tokens.borderHairline,
                          tokens.accentPrimary.withValues(alpha: 0.72),
                          t,
                        )!,
                        width: 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: tokens.accentPrimary.withValues(
                            alpha: 0.14 + 0.10 * t,
                          ),
                          blurRadius: 24,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: child,
                  ),
                );
              },
              child: Image.asset(
                'assets/icon/icon_foreground.png',
                fit: BoxFit.contain,
              ),
            ),
            SizedBox(height: tokens.gutterLg),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: tokens.titleCard,
            ),
            if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                widget.subtitle!,
                textAlign: TextAlign.center,
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Apple HIG ContentUnavailable-inspired Liquid Glass status, offline, and
/// error-recovery card usable across Home, Browse, Search, and Detail screens.
class PrisvaStatusView extends StatelessWidget {
  const PrisvaStatusView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.primaryLabel,
    this.primaryIcon = Icons.refresh_rounded,
    this.onPrimaryTap,
    this.secondaryLabel,
    this.secondaryIcon,
    this.onSecondaryTap,
    this.isChecking = false,
    this.showBrandEmblem = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? primaryLabel;
  final IconData primaryIcon;
  final VoidCallback? onPrimaryTap;
  final String? secondaryLabel;
  final IconData? secondaryIcon;
  final VoidCallback? onSecondaryTap;
  final bool isChecking;
  final bool showBrandEmblem;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(tokens.gutterXl),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusSheet),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: 60,
                height: 60,
                padding: showBrandEmblem ? const EdgeInsets.all(12) : null,
                decoration: BoxDecoration(
                  color: tokens.surfaceElevated,
                  borderRadius: BorderRadius.circular(tokens.radiusCard),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: showBrandEmblem
                    ? Image.asset(
                        'assets/icon/icon_foreground.png',
                        fit: BoxFit.contain,
                      )
                    : Icon(icon, size: 28, color: tokens.accentPrimary),
              ),
              if (showBrandEmblem)
                Positioned(
                  right: -6,
                  bottom: -6,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: tokens.surfaceElevated,
                      shape: BoxShape.circle,
                      border: Border.all(color: tokens.borderHairline),
                    ),
                    child: Icon(icon, size: 15, color: tokens.warning),
                  ),
                ),
            ],
          ),
          SizedBox(height: tokens.gutterMd),
          Text(title, textAlign: TextAlign.center, style: tokens.titleSection),
          SizedBox(height: tokens.gutterXs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: tokens.metaLabel.copyWith(
              color: tokens.textSecondary,
              height: 1.4,
            ),
          ),
          if (primaryLabel != null || secondaryLabel != null) ...[
            SizedBox(height: tokens.gutterLg),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: tokens.gutterSm,
              runSpacing: tokens.gutterSm,
              children: [
                if (primaryLabel != null && onPrimaryTap != null)
                  GlassPillButton(
                    label: isChecking ? 'Checking...' : primaryLabel!,
                    icon: primaryIcon,
                    isPrimary: true,
                    minHeight: 44,
                    horizontalPadding: 18,
                    onTap: isChecking ? () {} : onPrimaryTap!,
                  ),
                if (secondaryLabel != null && onSecondaryTap != null)
                  GlassPillButton(
                    label: secondaryLabel!,
                    icon: secondaryIcon,
                    minHeight: 44,
                    horizontalPadding: 16,
                    onTap: onSecondaryTap!,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class PrisvaSkeletonBlock extends StatelessWidget {
  const PrisvaSkeletonBlock({
    super.key,
    required this.height,
    this.width,
    this.borderRadius = 8,
  });

  final double? width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tokens.surfaceElevated,
            tokens.surface,
            tokens.surfaceElevated,
          ],
        ),
        border: Border.all(color: tokens.borderHairline),
      ),
    );
  }
}

class PrisvaPosterSkeleton extends StatelessWidget {
  const PrisvaPosterSkeleton({
    super.key,
    required this.width,
    this.showSubtitle = true,
  });

  final double width;
  final bool showSubtitle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PrisvaSkeletonBlock(
            width: width,
            height: width * 1.5,
            borderRadius: tokens.radiusCard,
          ),
          SizedBox(height: tokens.gutterSm),
          PrisvaSkeletonBlock(
            width: width * 0.78,
            height: 12,
            borderRadius: tokens.radiusPill,
          ),
          if (showSubtitle) ...[
            SizedBox(height: tokens.gutterXs),
            PrisvaSkeletonBlock(
              width: width * 0.52,
              height: 9,
              borderRadius: tokens.radiusPill,
            ),
          ],
        ],
      ),
    );
  }
}
