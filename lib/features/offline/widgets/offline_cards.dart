part of '../offline_screen.dart';

class _MatchedLocalPosterCard extends StatelessWidget {
  const _MatchedLocalPosterCard({
    required this.file,
    required this.onTap,
    required this.onMoreTap,
  });

  final LocalMediaFile file;
  final VoidCallback onTap;
  final VoidCallback onMoreTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onMoreTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PrisvaArtworkSurface(
                    colors: file.accentColors,
                    title: file.displayTitle,
                    imageUrl: file.posterUrl ?? file.backdropUrl,
                    memCacheWidth: 420,
                    showVignette: true,
                  ),
                  Positioned(
                    top: tokens.gutterXs,
                    left: tokens.gutterXs,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.scrimTop.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                      ),
                      child: Text(
                        file.sizeLabel,
                        style: tokens.badgeMicro.copyWith(
                          color: tokens.heroTextPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Semantics(
                      button: true,
                      label: 'More options for ${file.displayTitle}',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onMoreTap,
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: tokens.scrimTop.withValues(alpha: 0.78),
                              ),
                              child: Icon(
                                CupertinoIcons.ellipsis,
                                size: 15,
                                color: tokens.heroTextPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            file.year != null
                ? '${file.displayTitle} (${file.year})'
                : file.displayTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.titleCard,
          ),
          const SizedBox(height: 2),
          Text(
            file.codecBadge,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.badgeMicro.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _DetailInfoRow extends StatelessWidget {
  const _DetailInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: tokens.badgeMicro.copyWith(color: tokens.textSecondary),
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
          ),
        ),
      ],
    );
  }
}

class _RenameLocalTitleSheet extends StatefulWidget {
  const _RenameLocalTitleSheet({required this.initialTitle});

  final String initialTitle;

  @override
  State<_RenameLocalTitleSheet> createState() => _RenameLocalTitleSheetState();
}

class _RenameLocalTitleSheetState extends State<_RenameLocalTitleSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomInset =
        MediaQuery.viewInsetsOf(context).bottom +
        MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: GlassContainer(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.radiusHero),
          ),
          fillColor: tokens.surfaceElevated.withValues(
            alpha: tokens.isDark ? 0.94 : 0.97,
          ),
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterMd,
            tokens.gutterLg,
            tokens.gutterLg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: EdgeInsets.only(bottom: tokens.gutterMd),
                  decoration: BoxDecoration(
                    color: tokens.textMuted.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(tokens.radiusPill),
                  ),
                ),
              ),
              Text('Match Movie or Anime Title', style: tokens.titleSection),
              SizedBox(height: tokens.gutterXs),
              Text(
                'Clean up the filename to fetch the exact poster and details.',
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
              SizedBox(height: tokens.gutterMd),
              TextField(
                controller: _controller,
                autofocus: true,
                style: tokens.bodyPrimary,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Clean Title',
                  hintText: 'e.g. Ghost Train',
                ),
                onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
              ),
              SizedBox(height: tokens.gutterLg),
              Row(
                children: [
                  Expanded(
                    child: GlassPillButton(
                      label: 'Cancel',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                  SizedBox(width: tokens.gutterMd),
                  Expanded(
                    child: GlassPillButton(
                      label: 'Save & Match',
                      icon: Icons.auto_awesome_rounded,
                      isPrimary: true,
                      onTap: () =>
                          Navigator.of(context).pop(_controller.text.trim()),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
