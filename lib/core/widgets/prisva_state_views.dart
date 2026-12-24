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

class PrisvaSkeletonBlock extends StatefulWidget {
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
  State<PrisvaSkeletonBlock> createState() => _PrisvaSkeletonBlockState();
}

class _PrisvaSkeletonBlockState extends State<PrisvaSkeletonBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _animating = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    );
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
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final pulse = Color.lerp(
            tokens.surface,
            tokens.surfaceElevated,
            0.35 + (_controller.value * 0.65),
          )!;
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tokens.surface, pulse, tokens.surface],
              ),
              border: Border.all(color: tokens.borderHairline),
            ),
          );
        },
      ),
    );
  }
}

class PrisvaCastRowSkeleton extends StatelessWidget {
  const PrisvaCastRowSkeleton({super.key, this.count = 4});

  final int count;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      height: 118,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, _) => SizedBox(width: tokens.gutterMd),
        itemBuilder: (_, _) => SizedBox(
          width: 80,
          child: Column(
            children: [
              const PrisvaSkeletonBlock(
                width: 68,
                height: 68,
                borderRadius: 34,
              ),
              SizedBox(height: tokens.gutterXs),
              const PrisvaSkeletonBlock(width: 66, height: 11, borderRadius: 6),
              const SizedBox(height: 4),
              const PrisvaSkeletonBlock(width: 48, height: 9, borderRadius: 5),
            ],
          ),
        ),
      ),
    );
  }
}

class PrisvaEpisodeRowSkeleton extends StatelessWidget {
  const PrisvaEpisodeRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: EdgeInsets.all(tokens.gutterMd),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusCard),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Row(
        children: [
          PrisvaSkeletonBlock(
            width: 110,
            height: 62,
            borderRadius: tokens.radiusSm,
          ),
          SizedBox(width: tokens.gutterMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(
                  widthFactor: 0.78,
                  child: PrisvaSkeletonBlock(
                    height: 13,
                    borderRadius: tokens.radiusPill,
                  ),
                ),
                SizedBox(height: tokens.gutterXs),
                FractionallySizedBox(
                  widthFactor: 0.48,
                  child: PrisvaSkeletonBlock(
                    height: 10,
                    borderRadius: tokens.radiusPill,
                  ),
                ),
              ],
            ),
          ),
        ],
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

class PrisvaMediaRowSkeleton extends StatelessWidget {
  const PrisvaMediaRowSkeleton({
    super.key,
    this.posterWidth = 44,
    this.posterHeight = 66,
    this.includeThirdLine = false,
  });

  final double posterWidth;
  final double posterHeight;
  final bool includeThirdLine;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: EdgeInsets.all(tokens.gutterMd),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusCard),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Row(
        children: [
          PrisvaSkeletonBlock(
            width: posterWidth,
            height: posterHeight,
            borderRadius: tokens.radiusSm,
          ),
          SizedBox(width: tokens.gutterMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(
                  widthFactor: 0.78,
                  child: PrisvaSkeletonBlock(
                    height: 13,
                    borderRadius: tokens.radiusPill,
                  ),
                ),
                SizedBox(height: tokens.gutterXs),
                FractionallySizedBox(
                  widthFactor: 0.46,
                  child: PrisvaSkeletonBlock(
                    height: 10,
                    borderRadius: tokens.radiusPill,
                  ),
                ),
                if (includeThirdLine) ...[
                  SizedBox(height: tokens.gutterXs),
                  FractionallySizedBox(
                    widthFactor: 0.92,
                    child: PrisvaSkeletonBlock(
                      height: 9,
                      borderRadius: tokens.radiusPill,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Real layout-matched shimmer wireframe for Person / Character / Seiyuu detail screens.
class PrisvaPersonProfileSkeleton extends StatelessWidget {
  const PrisvaPersonProfileSkeleton({
    super.key,
    required this.onBack,
    this.isPosterAvatar = false,
  });

  final VoidCallback onBack;
  final bool isPosterAvatar;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        tokens.gutterLg,
        topInset + tokens.gutterMd,
        tokens.gutterLg,
        bottomInset + tokens.gutterXl,
      ),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            GlassCircleButton(
              size: 44,
              icon: Icons.arrow_back_ios_new_rounded,
              semanticLabel: 'Back',
              onTap: onBack,
            ),
            PrisvaSkeletonBlock(
              width: 44,
              height: 44,
              borderRadius: tokens.radiusPill,
            ),
          ],
        ),
        SizedBox(height: tokens.gutterMd),
        Center(
          child: PrisvaSkeletonBlock(
            width: isPosterAvatar ? 120 : 96,
            height: isPosterAvatar ? 170 : 96,
            borderRadius: isPosterAvatar ? tokens.radiusSheet : 48,
          ),
        ),
        SizedBox(height: tokens.gutterMd),
        Center(
          child: PrisvaSkeletonBlock(
            width: 180,
            height: 24,
            borderRadius: tokens.radiusSm,
          ),
        ),
        SizedBox(height: tokens.gutterXs),
        Center(
          child: PrisvaSkeletonBlock(
            width: 132,
            height: 14,
            borderRadius: tokens.radiusPill,
          ),
        ),
        SizedBox(height: tokens.gutterMd),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: tokens.gutterSm,
          runSpacing: tokens.gutterSm,
          children: [
            for (var i = 0; i < 3; i++)
              PrisvaSkeletonBlock(
                width: 82,
                height: 32,
                borderRadius: tokens.radiusPill,
              ),
          ],
        ),
        SizedBox(height: tokens.gutterXl),
        PrisvaSkeletonBlock(
          width: 140,
          height: 18,
          borderRadius: tokens.radiusPill,
        ),
        SizedBox(height: tokens.gutterMd),
        for (var i = 0; i < 4; i++) ...[
          const PrisvaMediaRowSkeleton(),
          if (i < 3) SizedBox(height: tokens.gutterSm),
        ],
      ],
    );
  }
}

/// Real layout-matched shimmer wireframe for TMDB Franchise Collection screens.
class PrisvaCollectionDetailSkeleton extends StatelessWidget {
  const PrisvaCollectionDetailSkeleton({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return ListView(
      padding: EdgeInsets.only(bottom: bottomInset + tokens.gutterXl),
      children: [
        SizedBox(
          height: 260 + topInset,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const PrisvaSkeletonBlock(height: 260, borderRadius: 0),
              Positioned(
                top: topInset + tokens.gutterMd,
                left: tokens.gutterLg,
                child: GlassCircleButton(
                  size: 44,
                  icon: Icons.arrow_back_ios_new_rounded,
                  semanticLabel: 'Back',
                  onTap: onBack,
                ),
              ),
              Positioned(
                left: tokens.gutterLg,
                right: tokens.gutterLg,
                bottom: tokens.gutterMd,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PrisvaSkeletonBlock(
                      width: 220,
                      height: 24,
                      borderRadius: tokens.radiusSm,
                    ),
                    SizedBox(height: tokens.gutterXs),
                    PrisvaSkeletonBlock(
                      width: 130,
                      height: 14,
                      borderRadius: tokens.radiusPill,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.all(tokens.gutterLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PrisvaSkeletonBlock(
                width: 150,
                height: 18,
                borderRadius: tokens.radiusPill,
              ),
              SizedBox(height: tokens.gutterMd),
              for (var i = 0; i < 4; i++) ...[
                const PrisvaMediaRowSkeleton(
                  posterWidth: 56,
                  posterHeight: 84,
                  includeThirdLine: true,
                ),
                if (i < 3) SizedBox(height: tokens.gutterMd),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
