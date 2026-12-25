import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/data/sources/external_source_resolver.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/local_player_launcher.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

/// Apple-style long-press quick action sheet for any PosterCard across the app.
Future<void> showMediaQuickActionsSheet(
  BuildContext context, {
  required MediaItem item,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (ctx) {
      final bottomInset = MediaQuery.paddingOf(ctx).bottom;
      return SafeArea(
        top: false,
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
            bottomInset + tokens.gutterMd,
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
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.titleSection,
              ),
              Text(
                '${item.year} · ${item.type.name.toUpperCase()} · ${item.qualityBadge}',
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
              SizedBox(height: tokens.gutterMd),
              ListTile(
                leading: Icon(
                  Icons.info_outline_rounded,
                  color: tokens.textPrimary,
                ),
                title: Text('Open Details', style: tokens.titleCard),
                onTap: () {
                  Navigator.of(ctx).pop();
                  context.push('/detail/${item.id}');
                },
              ),
              if (!item.isUpcoming())
                ListTile(
                  leading: Icon(
                    Icons.download_outlined,
                    color: tokens.accentPrimary,
                  ),
                  title: Text('Downloads & Torrents', style: tokens.titleCard),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    showDownloadOptionsSheet(context, item: item);
                  },
                ),
              ListTile(
                leading: Icon(
                  Icons.bookmark_outline_rounded,
                  color: tokens.textPrimary,
                ),
                title: Text('Library Status', style: tokens.titleCard),
                onTap: () {
                  Navigator.of(ctx).pop();
                  showLibraryStatusSheet(context, item: item);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Library status picker + personal score selector sheet.
Future<void> showLibraryStatusSheet(
  BuildContext context, {
  required MediaItem item,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (ctx) => _LibraryStatusSheet(item: item),
  );
}

class _LibraryStatusSheet extends ConsumerWidget {
  const _LibraryStatusSheet({required this.item});

  final MediaItem item;

  static const _options = [
    (
      status: LibraryStatus.watching,
      label: 'Watching',
      icon: Icons.play_circle_outline_rounded,
    ),
    (
      status: LibraryStatus.planning,
      label: 'Planning to Watch',
      icon: Icons.bookmark_outline_rounded,
    ),
    (
      status: LibraryStatus.completed,
      label: 'Completed',
      icon: Icons.check_circle_outline_rounded,
    ),
    (
      status: LibraryStatus.onHold,
      label: 'On Hold',
      icon: Icons.pause_circle_outline_rounded,
    ),
    (
      status: LibraryStatus.dropped,
      label: 'Dropped',
      icon: Icons.cancel_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final entry = ref.watch(
      libraryControllerProvider.select((s) => s.findByMediaId(item.id)),
    );
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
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
            bottomInset + tokens.gutterLg,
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
              Text(item.title, style: tokens.titleSection),
              Text(
                'Save tracking state to Library',
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
              SizedBox(height: tokens.gutterMd),
              ..._options.map((opt) {
                final selected = entry?.status == opt.status;
                return Padding(
                  padding: EdgeInsets.only(bottom: tokens.gutterXs),
                  child: Material(
                    color: selected
                        ? tokens.accentPrimary.withValues(alpha: 0.14)
                        : tokens.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.radiusCard),
                      side: BorderSide(
                        color: selected
                            ? tokens.accentPrimary
                            : tokens.borderHairline,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: Icon(
                        opt.icon,
                        color: selected
                            ? tokens.accentPrimary
                            : tokens.textPrimary,
                      ),
                      title: Text(opt.label, style: tokens.titleCard),
                      trailing: selected
                          ? Icon(
                              Icons.check_rounded,
                              color: tokens.accentPrimary,
                            )
                          : null,
                      onTap: () {
                        ref
                            .read(libraryControllerProvider.notifier)
                            .setStatus(item, opt.status);
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                );
              }),
              if (entry != null) ...[
                SizedBox(height: tokens.gutterSm),
                Center(
                  child: TextButton(
                    onPressed: () {
                      ref
                          .read(libraryControllerProvider.notifier)
                          .removeEntry(item.id);
                      Navigator.of(context).pop();
                    },
                    child: Text(
                      'Remove from Library',
                      style: tokens.metaLabel.copyWith(color: tokens.danger),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Offline Download Mirror & Subtitle Selection Bottom Sheet.
Future<void> showDownloadOptionsSheet(
  BuildContext context, {
  required MediaItem item,
  List<StreamCandidate> streams = const [],
  String? episodeLabel,
  int seasonNumber = 1,
  int episodeNumber = 1,
  bool isDub = false,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (ctx) => _DownloadOptionsSheet(
      item: item,
      initialStreams: streams,
      episodeLabel: episodeLabel,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
      isDub: isDub,
    ),
  );
}

class _DownloadOptionsSheet extends ConsumerStatefulWidget {
  const _DownloadOptionsSheet({
    required this.item,
    required this.initialStreams,
    this.episodeLabel,
    this.seasonNumber = 1,
    this.episodeNumber = 1,
    this.isDub = false,
  });

  final MediaItem item;
  final List<StreamCandidate> initialStreams;
  final String? episodeLabel;
  final int seasonNumber;
  final int episodeNumber;
  final bool isDub;

  @override
  ConsumerState<_DownloadOptionsSheet> createState() =>
      _DownloadOptionsSheetState();
}

class _DownloadOptionsSheetState extends ConsumerState<_DownloadOptionsSheet> {
  int _selectedIdx = 0;
  int _selectedMagnetIdx = 0;
  String _qualityFilter = 'All';
  String _languageFilter = 'All';
  bool _includeSubtitles = true;
  bool _isResolving = false;
  bool _isEnqueuing = false;
  late List<StreamCandidate> _streams;
  StreamSubscription<List<StreamCandidate>>? _progressiveSub;

  @override
  void initState() {
    super.initState();
    _streams = widget.initialStreams;
    final needsEpisodeFetch =
        widget.item.type != MediaType.movie &&
        (widget.seasonNumber > 1 || widget.episodeNumber > 1 || widget.isDub);
    if (_streams.isEmpty || needsEpisodeFetch) {
      Future.microtask(_resolveMirrorsProgressively);
    }
  }

  @override
  void dispose() {
    _progressiveSub?.cancel();
    super.dispose();
  }

  Future<void> _resolveMirrorsProgressively() async {
    if (!mounted) return;
    final enabledSources = ref
        .read(sourcesControllerProvider)
        .where((s) => s.isEnabled)
        .toList();
    if (enabledSources.isEmpty) return;

    await _progressiveSub?.cancel();
    if (!mounted) return;
    setState(() => _isResolving = true);
    final mode = ref.read(featureFlagsProvider).sourcePriorityMode;
    final stream = ref
        .read(externalSourceResolverProvider)
        .resolveStreamsProgressively(
          sources: enabledSources,
          priorityMode: mode,
          query: StreamResolutionQuery(
            item: widget.item,
            season: widget.seasonNumber,
            episode: widget.episodeNumber,
            isDub: widget.isDub,
          ),
        );
    _progressiveSub = stream.listen(
      (resolved) {
        if (!mounted) return;
        setState(() {
          if (resolved.isNotEmpty) {
            _streams = resolved;
          }
          _selectedIdx = 0;
          _selectedMagnetIdx = 0;
        });
      },
      onError: (_) {
        if (!mounted) return;
        setState(() => _isResolving = false);
      },
      onDone: () {
        if (!mounted) return;
        setState(() => _isResolving = false);
      },
    );
  }

  static String _sizeLabelFor(StreamCandidate s) {
    final bytes = s.sizeBytes;
    if (bytes != null && bytes > 0) {
      if (bytes >= 1024 * 1024 * 1024) {
        return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
      }
      return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
    }
    return s.format.toUpperCase();
  }

  static int _qualitySortRank(String quality) {
    final q = quality.toLowerCase();
    if (q.contains('8k') || q.contains('4320')) return 5;
    if (q.contains('4k') || q.contains('2160')) return 4;
    if (q.contains('1080')) return 3;
    if (q.contains('720')) return 2;
    if (q.contains('480')) return 1;
    return 0;
  }

  static List<StreamCandidate> _sortTorrents(List<StreamCandidate> list) {
    final sorted = [...list];
    sorted.sort((a, b) {
      final aSeeds = a.seeders ?? 0;
      final bSeeds = b.seeders ?? 0;
      final aTier = aSeeds >= 10 ? 2 : (aSeeds > 0 ? 1 : 0);
      final bTier = bSeeds >= 10 ? 2 : (bSeeds > 0 ? 1 : 0);
      if (aTier != bTier) return bTier.compareTo(aTier);
      final qDiff = _qualitySortRank(b.quality) - _qualitySortRank(a.quality);
      if (qDiff != 0) return qDiff;
      return bSeeds.compareTo(aSeeds);
    });
    return sorted;
  }

  Future<void> _copyMagnet(String magnetUrl) async {
    await Clipboard.setData(ClipboardData(text: magnetUrl));
    unawaited(HapticFeedback.lightImpact());
    if (!mounted) return;
    PrisvaToast.show(
      context,
      'Magnet link copied to clipboard',
      icon: Icons.copy_rounded,
    );
  }

  Widget _metaPill(
    PrisvaTokens tokens,
    String text, {
    Color? foreground,
    Color? background,
    Color? borderColor,
    Widget? leading,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background ?? tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(tokens.radiusPill),
        border: Border.all(color: borderColor ?? tokens.borderHairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[leading, const SizedBox(width: 4)],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.badgeMicro.copyWith(
                color: foreground ?? tokens.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterPill(
    PrisvaTokens tokens, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? tokens.accentPrimary : tokens.surface,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          border: Border.all(
            color: selected ? tokens.accentPrimary : tokens.borderHairline,
          ),
        ),
        child: Text(
          label,
          style: tokens.badgeMicro.copyWith(
            color: selected ? tokens.onAccent : tokens.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final enabledSources = ref
        .watch(sourcesControllerProvider)
        .where((s) => s.isEnabled)
        .toList();
    final downloadable = _streams.where((s) => s.isDownloadable).toList();
    final allMagnets = _sortTorrents(
      _streams.where((s) => s.isMagnet).toList(),
    );

    final availableLanguages = <String>{
      for (final m in allMagnets) ...m.audioLanguages,
    }.toList();

    final magnetStreams = allMagnets.where((m) {
      if (_qualityFilter != 'All') {
        final q = _qualityFilter.toLowerCase();
        final matchesQuality =
            m.quality.toLowerCase().contains(q) ||
            (q == '4k' && m.quality.toLowerCase().contains('2160'));
        if (!matchesQuality) return false;
      }
      if (_languageFilter != 'All' &&
          !m.audioLanguages.contains(_languageFilter)) {
        return false;
      }
      return true;
    }).toList();

    final safeSelectedIdx =
        downloadable.isNotEmpty && _selectedIdx < downloadable.length
        ? _selectedIdx
        : 0;
    final selectedStream = downloadable.isNotEmpty
        ? downloadable[safeSelectedIdx]
        : null;
    final safeMagnetIdx =
        magnetStreams.isNotEmpty && _selectedMagnetIdx < magnetStreams.length
        ? _selectedMagnetIdx
        : 0;
    final selectedMagnet = magnetStreams.isNotEmpty
        ? magnetStreams[safeMagnetIdx]
        : null;

    final typeTag = switch (widget.item.type) {
      MediaType.anime => 'Anime',
      MediaType.series => 'Series',
      _ => 'Movie',
    };

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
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
            bottomInset + tokens.gutterLg,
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
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Downloads & Torrents',
                          style: tokens.titleSection,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.episodeLabel != null
                              ? '$typeTag · ${widget.item.title} · ${widget.episodeLabel}'
                              : '$typeTag · ${widget.item.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isResolving)
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.accentPrimary,
                      ),
                    ),
                ],
              ),
              SizedBox(height: tokens.gutterMd),
              if (enabledSources.isEmpty)
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(tokens.gutterMd),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Text(
                    'Add an enabled JSON, Stremio, or M3U source first to download movies, series, or anime.',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                )
              else if (_isResolving &&
                  downloadable.isEmpty &&
                  allMagnets.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: tokens.gutterMd),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: tokens.accentPrimary,
                        ),
                      ),
                      SizedBox(width: tokens.gutterMd),
                      Expanded(
                        child: Text(
                          'Fetching live $typeTag download & torrent mirrors…',
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else if (downloadable.isEmpty && allMagnets.isEmpty)
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(tokens.gutterMd),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Text(
                    'No downloadable stream found. WebView embed pages are stream-only.',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                )
              else ...[
                if (downloadable.isNotEmpty) ...[
                  Text(
                    'Direct Offline Downloads',
                    style: tokens.badgeMicro.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  SizedBox(height: tokens.gutterXs),
                  ...List.generate(downloadable.length, (i) {
                    final candidate = downloadable[i];
                    final active = safeSelectedIdx == i;
                    return Padding(
                      padding: EdgeInsets.only(bottom: tokens.gutterXs),
                      child: Material(
                        color: active
                            ? tokens.accentPrimary.withValues(alpha: 0.14)
                            : tokens.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusCard,
                          ),
                          side: BorderSide(
                            color: active
                                ? tokens.accentPrimary
                                : tokens.borderHairline,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          title: Text(
                            candidate.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.titleCard,
                          ),
                          subtitle: Text(
                            '${candidate.sourceName} · ${candidate.quality}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                          trailing: Text(
                            _sizeLabelFor(candidate),
                            style: tokens.badgeMicro.copyWith(
                              color: active
                                  ? tokens.accentPrimary
                                  : tokens.textSecondary,
                            ),
                          ),
                          onTap: () => setState(() => _selectedIdx = i),
                        ),
                      ),
                    );
                  }),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Include Subtitle Tracks',
                      style: tokens.titleCard,
                    ),
                    value: _includeSubtitles,
                    onChanged: (v) => setState(() => _includeSubtitles = v),
                  ),
                ],
                if (allMagnets.isNotEmpty) ...[
                  if (downloadable.isNotEmpty)
                    SizedBox(height: tokens.gutterSm),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Torrent Downloads (${magnetStreams.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.badgeMicro.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Opens External Torrent App',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.badgeMicro.copyWith(
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.gutterXs),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final q in const ['All', '4K', '1080p', '720p'])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: _filterPill(
                              tokens,
                              label: q,
                              selected: _qualityFilter == q,
                              onTap: () => setState(() {
                                _qualityFilter = q;
                                _selectedMagnetIdx = 0;
                              }),
                            ),
                          ),
                        if (availableLanguages.isNotEmpty) ...[
                          Container(
                            width: 1,
                            height: 18,
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            color: tokens.borderHairline,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: _filterPill(
                              tokens,
                              label: 'All Lang',
                              selected: _languageFilter == 'All',
                              onTap: () => setState(() {
                                _languageFilter = 'All';
                                _selectedMagnetIdx = 0;
                              }),
                            ),
                          ),
                          for (final lang in availableLanguages)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: _filterPill(
                                tokens,
                                label: lang,
                                selected: _languageFilter == lang,
                                onTap: () => setState(() {
                                  _languageFilter = lang;
                                  _selectedMagnetIdx = 0;
                                }),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(height: tokens.gutterSm),
                  if (magnetStreams.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(tokens.gutterMd),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(tokens.radiusCard),
                        border: Border.all(color: tokens.borderHairline),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'No torrent mirrors match $_qualityFilter${_languageFilter == 'All' ? '' : ' · $_languageFilter'}.',
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _qualityFilter = 'All';
                              _languageFilter = 'All';
                              _selectedMagnetIdx = 0;
                            }),
                            child: const Text('Reset'),
                          ),
                        ],
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 300),
                      child: ListView.builder(
                        primary: false,
                        shrinkWrap: true,
                        itemCount: magnetStreams.length,
                        itemBuilder: (context, i) {
                          final candidate = magnetStreams[i];
                          final active =
                              downloadable.isEmpty && safeMagnetIdx == i;
                          final seeds = candidate.seeders;
                          final seedColor = seeds == null || seeds == 0
                              ? tokens.textMuted
                              : (seeds >= 10 ? tokens.success : tokens.warning);
                          final providerText =
                              candidate.providerName?.isNotEmpty == true
                              ? candidate.providerName!
                              : candidate.sourceName;

                          return Padding(
                            padding: EdgeInsets.only(bottom: tokens.gutterXs),
                            child: Material(
                              color: active
                                  ? tokens.accentPrimary.withValues(alpha: 0.14)
                                  : tokens.surface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusCard,
                                ),
                                side: BorderSide(
                                  color: active
                                      ? tokens.accentPrimary
                                      : tokens.borderHairline,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  if (downloadable.isEmpty) {
                                    setState(() => _selectedMagnetIdx = i);
                                  } else {
                                    LocalPlayerLauncher.openMagnetIntent(
                                      context,
                                      candidate.url,
                                    );
                                  }
                                },
                                child: Padding(
                                  padding: EdgeInsets.all(tokens.gutterSm),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              candidate.label,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: tokens.titleCard,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Copy Magnet Link',
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                              minWidth: 32,
                                              minHeight: 32,
                                            ),
                                            icon: Icon(
                                              Icons.copy_rounded,
                                              size: 16,
                                              color: tokens.textSecondary,
                                            ),
                                            onPressed: () =>
                                                _copyMagnet(candidate.url),
                                          ),
                                          IconButton(
                                            tooltip: 'Open in Torrent App',
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                              minWidth: 32,
                                              minHeight: 32,
                                            ),
                                            icon: Icon(
                                              Icons.open_in_new_rounded,
                                              size: 17,
                                              color: tokens.accentPrimary,
                                            ),
                                            onPressed: () =>
                                                LocalPlayerLauncher.openMagnetIntent(
                                                  context,
                                                  candidate.url,
                                                ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          _metaPill(
                                            tokens,
                                            candidate.quality,
                                            foreground: tokens.accentPrimary,
                                            borderColor: tokens.accentPrimary
                                                .withValues(alpha: 0.45),
                                          ),
                                          _metaPill(
                                            tokens,
                                            _sizeLabelFor(candidate),
                                          ),
                                          _metaPill(tokens, providerText),
                                          if (seeds != null)
                                            _metaPill(
                                              tokens,
                                              '$seeds seeds',
                                              foreground: seedColor,
                                              leading: Container(
                                                width: 6,
                                                height: 6,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: seedColor,
                                                ),
                                              ),
                                            ),
                                          if (candidate
                                              .audioLanguages
                                              .isNotEmpty)
                                            _metaPill(
                                              tokens,
                                              candidate.audioLanguages.join(
                                                ' · ',
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ],
              SizedBox(height: tokens.gutterMd),
              SizedBox(
                width: double.infinity,
                child: enabledSources.isEmpty
                    ? GlassPillButton(
                        label: 'Add Streaming Source First',
                        icon: Icons.extension_outlined,
                        isPrimary: true,
                        onTap: () {
                          Navigator.of(context).pop();
                          context.push('/settings/sources');
                        },
                      )
                    : (downloadable.isEmpty && selectedMagnet != null
                          ? Row(
                              children: [
                                Expanded(
                                  child: GlassPillButton(
                                    label: 'Open Torrent App ↗',
                                    icon: Icons.open_in_new_rounded,
                                    isPrimary: true,
                                    onTap: () =>
                                        LocalPlayerLauncher.openMagnetIntent(
                                          context,
                                          selectedMagnet.url,
                                        ),
                                  ),
                                ),
                                SizedBox(width: tokens.gutterSm),
                                GlassCircleButton(
                                  size: 46,
                                  icon: Icons.copy_rounded,
                                  semanticLabel: 'Copy Magnet',
                                  onTap: () => _copyMagnet(selectedMagnet.url),
                                ),
                              ],
                            )
                          : (downloadable.isEmpty
                                ? GlassPillButton(
                                    label: _isResolving
                                        ? 'Checking Sources…'
                                        : 'Close',
                                    isPrimary: false,
                                    onTap: () => Navigator.of(context).pop(),
                                  )
                                : GlassPillButton(
                                    label: _isEnqueuing
                                        ? 'Starting Download…'
                                        : 'Download Offline (${selectedStream != null ? _sizeLabelFor(selectedStream) : ''})',
                                    icon: Icons.download_rounded,
                                    isPrimary: true,
                                    onTap: () async {
                                      if (_isEnqueuing ||
                                          selectedStream == null) {
                                        return;
                                      }
                                      setState(() => _isEnqueuing = true);
                                      await ref
                                          .read(prisvaPermissionServiceProvider)
                                          .ensurePermission(
                                            context,
                                            PrisvaPermissionScope.notifications,
                                            optionalFeature: true,
                                          );
                                      ref.invalidate(permissionsStatusProvider);
                                      final result = await ref
                                          .read(
                                            offlineControllerProvider.notifier,
                                          )
                                          .enqueueStreamDownload(
                                            item: widget.item,
                                            stream: selectedStream,
                                            includeSubtitles: _includeSubtitles,
                                            episodeLabel: widget.episodeLabel,
                                          );
                                      if (!context.mounted) return;
                                      Navigator.of(context).pop();
                                      PrisvaToast.show(
                                        context,
                                        result.ok
                                            ? 'Downloading ${widget.item.title} offline'
                                            : (result.errorMessage ??
                                                  'Download unavailable for this mirror'),
                                        icon: result.ok
                                            ? Icons.download_done_rounded
                                            : Icons.info_outline_rounded,
                                      );
                                    },
                                  ))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Stream / Source Mirror Picker Sheet triggered from Detail or Player HUD.
Future<void> showStreamPickerSheet(
  BuildContext context, {
  required MediaDetailBundle bundle,
  required ValueChanged<StreamCandidate> onSelectStream,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (ctx) {
      final bottomInset = MediaQuery.paddingOf(ctx).bottom;
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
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
              bottomInset + tokens.gutterLg,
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
                Text('Select Stream Source', style: tokens.titleSection),
                Text(
                  bundle.streams.isEmpty
                      ? 'No user sources active yet'
                      : 'Matched across active user sources',
                  style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
                ),
                SizedBox(height: tokens.gutterMd),
                if (bundle.streams.where((s) => !s.isMagnet).isEmpty)
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(tokens.gutterLg),
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(tokens.radiusCard),
                      border: Border.all(color: tokens.borderHairline),
                    ),
                    child: Column(
                      children: [
                        Text(
                          bundle.streams.any((s) => s.isMagnet)
                              ? 'No streaming mirror found, but torrent download mirrors are available.'
                              : 'Prisva has zero built-in piracy/demo streams. Add your own JSON, JS, or M3U source to stream directly.',
                          textAlign: TextAlign.center,
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                        SizedBox(height: tokens.gutterMd),
                        GlassPillButton(
                          label: bundle.streams.any((s) => s.isMagnet)
                              ? 'Open Torrent Downloads'
                              : 'Open Sources Manager',
                          icon: bundle.streams.any((s) => s.isMagnet)
                              ? Icons.download_rounded
                              : Icons.extension_outlined,
                          isPrimary: true,
                          onTap: () {
                            Navigator.of(ctx).pop();
                            if (bundle.streams.any((s) => s.isMagnet)) {
                              showDownloadOptionsSheet(
                                context,
                                item: bundle.item,
                                streams: bundle.streams,
                              );
                            } else {
                              context.push('/settings/sources');
                            }
                          },
                        ),
                      ],
                    ),
                  )
                else ...[
                  for (final stream in bundle.streams.where((s) => !s.isMagnet))
                    Padding(
                      padding: EdgeInsets.only(bottom: tokens.gutterSm),
                      child: Material(
                        color: tokens.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusCard,
                          ),
                          side: BorderSide(color: tokens.borderHairline),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          title: Text(
                            stream.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.titleCard,
                          ),
                          subtitle: Text(
                            '${stream.sourceName} · ${stream.format.toUpperCase()} · ${stream.latencyMs}ms',
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                          trailing: Icon(
                            Icons.play_arrow_rounded,
                            color: tokens.accentPrimary,
                          ),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            onSelectStream(stream);
                          },
                        ),
                      ),
                    ),
                ],
                SizedBox(height: tokens.gutterSm),
                if (bundle.streams.any((s) => !s.isMagnet))
                  Center(
                    child: TextButton.icon(
                      icon: Icon(
                        Icons.open_in_new_rounded,
                        size: 16,
                        color: tokens.textSecondary,
                      ),
                      label: Text(
                        'Open in External Player (VLC / System)',
                        style: tokens.metaLabel.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                      onPressed: () {
                        final firstPlayable = bundle.streams
                            .where((s) => !s.isMagnet)
                            .first;
                        final uri = PrisvaSecurityGuard.validateMediaUri(
                          firstPlayable.url,
                          allowLocalNetwork: firstPlayable.allowLocalNetwork,
                        );
                        Navigator.of(ctx).pop();
                        if (uri != null) {
                          launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<void> showFirstPlayGuideSheet(
  BuildContext context, {
  required MediaItem item,
  required bool hasActiveSource,
  required VoidCallback onAddSource,
  required VoidCallback onPlayLocalFile,
  required VoidCallback onWatchTrailer,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: GlassContainer(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusHero),
        ),
        fillColor: tokens.surfaceElevated.withValues(
          alpha: tokens.isDark ? 0.96 : 0.98,
        ),
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          MediaQuery.paddingOf(sheetContext).bottom + tokens.gutterLg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hasActiveSource ? 'No stream found yet' : 'Ready when you are',
              style: tokens.titleSection,
            ),
            SizedBox(height: tokens.gutterXs),
            Text(
              hasActiveSource
                  ? 'Your sources don\'t have a playable stream for ${item.title}. Try a local video or a trailer.'
                  : 'Add your own streaming source to play ${item.title}, or open a local video.',
              style: tokens.metaLabel.copyWith(
                color: tokens.textSecondary,
                height: 1.4,
              ),
            ),
            SizedBox(height: tokens.gutterLg),
            GlassPillButton(
              label: 'Add a source',
              icon: Icons.extension_outlined,
              isPrimary: true,
              onTap: () {
                Navigator.of(sheetContext).pop();
                onAddSource();
              },
            ),
            SizedBox(height: tokens.gutterSm),
            GlassPillButton(
              label: 'Play local file',
              icon: Icons.folder_open_outlined,
              onTap: () {
                Navigator.of(sheetContext).pop();
                onPlayLocalFile();
              },
            ),
            SizedBox(height: tokens.gutterSm),
            GlassPillButton(
              label: 'Watch trailer',
              icon: Icons.smart_display_outlined,
              onTap: () {
                Navigator.of(sheetContext).pop();
                onWatchTrailer();
              },
            ),
          ],
        ),
      ),
    ),
  );
}
