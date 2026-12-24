part of '../media_detail_screen.dart';

extension _DetailAnimeWatchOrder on _MediaDetailScreenState {
  bool _isMainProgressionNode(WatchOrderNode node) {
    final rel = node.relationType.toUpperCase();
    final fmt = (node.formatLabel ?? '').toUpperCase();
    if (rel == 'PREQUEL' ||
        rel == 'PARENT' ||
        rel == 'MAIN' ||
        rel == 'SEQUEL') {
      return fmt != 'MOVIE' && fmt != 'SPECIAL';
    }
    return fmt == 'TV';
  }

  List<Widget> _buildWatchOrderSection(
    BuildContext context,
    MediaDetailBundle bundle,
  ) {
    final tokens = context.tokens;
    final sorted = _sortedWatchOrder(bundle.watchOrder);
    final mainNodes = sorted.where(_isMainProgressionNode).toList();
    final sideNodes = sorted.where((n) => !_isMainProgressionNode(n)).toList();
    final showFilters = mainNodes.isNotEmpty && sideNodes.isNotEmpty;

    final effectiveFilter = showFilters ? _watchOrderFilter : 'All';
    final filtered = switch (effectiveFilter) {
      'Main & Seasons' => mainNodes,
      'Movies & OVA' => sideNodes,
      _ => sorted,
    };

    return [
      if (showFilters) ...[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: ['All', 'Main & Seasons', 'Movies & OVA'].map((filter) {
              final selected = effectiveFilter == filter;
              final count = switch (filter) {
                'Main & Seasons' => mainNodes.length,
                'Movies & OVA' => sideNodes.length,
                _ => sorted.length,
              };
              return Padding(
                padding: EdgeInsets.only(right: tokens.gutterSm),
                child: GestureDetector(
                  onTap: () => _mutate(() => _watchOrderFilter = filter),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.gutterMd,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? tokens.accentPrimary : tokens.surface,
                      borderRadius: BorderRadius.circular(tokens.radiusPill),
                      border: selected
                          ? null
                          : Border.all(color: tokens.borderHairline),
                    ),
                    child: Text(
                      '$filter ($count)',
                      style: tokens.metaLabel.copyWith(
                        color: selected
                            ? tokens.onAccent
                            : tokens.textSecondary,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        SizedBox(height: tokens.gutterMd),
      ],
      ...filtered.asMap().entries.map((entry) {
        final stepNumber = (entry.key + 1).toString().padLeft(2, '0');
        final node = entry.value;
        final isMain =
            node.isCurrent || node.relationType.toUpperCase() == 'MAIN';
        final epLabel = node.episodeCount != null && node.episodeCount! > 0
            ? '${node.episodeCount} Eps'
            : null;
        final metaParts = <String>[?epLabel, '${node.year}'];
        return Padding(
          padding: EdgeInsets.only(bottom: tokens.gutterSm),
          child: PrisvaStaggerEntrance(
            index: entry.key,
            child: Material(
              color: tokens.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(tokens.radiusCard),
                side: BorderSide(
                  color: isMain
                      ? tokens.accentPrimary.withValues(alpha: 0.55)
                      : tokens.borderHairline,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: node.isCurrent
                    ? () => _mutate(() => _animeTab = 0)
                    : () => context.push('/detail/${node.mediaId}'),
                child: Padding(
                  padding: EdgeInsets.all(tokens.gutterMd),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isMain
                              ? tokens.accentPrimary
                              : tokens.surfaceElevated,
                          shape: BoxShape.circle,
                          border: isMain
                              ? null
                              : Border.all(color: tokens.borderHairline),
                        ),
                        child: Text(
                          stepNumber,
                          style: tokens.badgeMicro.copyWith(
                            color: isMain
                                ? tokens.onAccent
                                : tokens.textSecondary,
                          ),
                        ),
                      ),
                      SizedBox(width: tokens.gutterSm),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                        child: SizedBox(
                          width: 40,
                          height: 58,
                          child: PrisvaArtworkSurface(
                            colors: bundle.item.accentColors,
                            title: node.title,
                            imageUrl: node.posterUrl,
                            memCacheWidth: 160,
                            showVignette: false,
                            icon: Icons.auto_awesome_outlined,
                          ),
                        ),
                      ),
                      SizedBox(width: tokens.gutterMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              node.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.titleCard,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.accentPrimary.withValues(
                                      alpha: 0.16,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    node.relationType.replaceAll('_', ' '),
                                    style: tokens.badgeMicro.copyWith(
                                      color: tokens.accentPrimary,
                                    ),
                                  ),
                                ),
                                if (node.formatLabel != null &&
                                    node.formatLabel!.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.surfaceElevated,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: tokens.borderHairline,
                                      ),
                                    ),
                                    child: Text(
                                      node.formatLabel!,
                                      style: tokens.badgeMicro.copyWith(
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  ),
                                Text(
                                  metaParts.join(' · '),
                                  style: tokens.metaLabel.copyWith(
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: tokens.gutterXs),
                      if (node.isCurrent)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.accentPrimary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(
                              tokens.radiusPill,
                            ),
                          ),
                          child: Text(
                            'Current',
                            style: tokens.badgeMicro.copyWith(
                              color: tokens.accentPrimary,
                            ),
                          ),
                        )
                      else
                        Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.textSecondary,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }),
      Container(
        padding: EdgeInsets.all(tokens.gutterMd),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(tokens.radiusCard),
          border: Border.all(color: tokens.borderHairline),
        ),
        child: Row(
          children: [
            Icon(
              Icons.account_tree_outlined,
              size: 18,
              color: tokens.textSecondary,
            ),
            SizedBox(width: tokens.gutterSm),
            Expanded(
              child: Text(
                bundle.episodes.length > 24
                    ? 'AniList sequence · Use the Ep dropdown in Episodes to jump across all ${bundle.episodes.length} episodes.'
                    : 'AniList release timeline · Tap any prequel, sequel, or film to open it.',
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
            ),
          ],
        ),
      ),
    ];
  }
}

List<WatchOrderNode> _sortedWatchOrder(List<WatchOrderNode> raw) {
  const rank = <String, int>{
    'PREQUEL': 0,
    'PARENT': 1,
    'MAIN': 2,
    'SEQUEL': 3,
    'SUMMARY': 4,
    'COMPILATION': 4,
    'SIDE_STORY': 5,
    'SPIN_OFF': 6,
    'ALTERNATIVE': 7,
  };
  const formatRank = <String, int>{
    'TV': 0,
    'ONA': 1,
    'MOVIE': 2,
    'OVA': 3,
    'TV SHORT': 4,
    'SPECIAL': 5,
  };
  final list = List<WatchOrderNode>.from(raw);
  list.sort((a, b) {
    final ra = rank[a.relationType.toUpperCase()] ?? 8;
    final rb = rank[b.relationType.toUpperCase()] ?? 8;
    if (ra != rb) return ra.compareTo(rb);
    final fa = formatRank[(a.formatLabel ?? '').toUpperCase()] ?? 6;
    final fb = formatRank[(b.formatLabel ?? '').toUpperCase()] ?? 6;
    if (fa != fb) return fa.compareTo(fb);
    return a.year.compareTo(b.year);
  });
  return list;
}
