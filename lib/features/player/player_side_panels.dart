import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/features/offline/local_player_launcher.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';

enum PlayerPanelType {
  speedAspectSleep, // PS1 (Common)
  sources, // PS2 (Online 3)
  audioSubsScript, // PS3 (Movie & Series)
  chapters, // PS4 (Movie & Local MKV)
  seriesEpisodes, // PS5 (Series)
  animeEpisodes, // PS6 (Anime)
  animeAudioSubs, // PS7 (Anime)
  localBoostSync, // PS8 (Local MKV)
}

/// Right-anchored floating Liquid Glass side drawer (`PS1`–`PS8`) for Landscape HUD.
class PlayerSidePanel extends ConsumerStatefulWidget {
  const PlayerSidePanel({
    super.key,
    required this.panel,
    required this.state,
    required this.mode,
    required this.bundle,
    required this.onClose,
    required this.onSeek,
    required this.onRateChanged,
    required this.onAspectChanged,
    required this.onStreamSelected,
    required this.onVolumeBoostChanged,
    required this.onAudioDelayChanged,
    required this.onSubtitleDelayChanged,
    required this.onAudioTrackChanged,
    required this.onSubtitleTrackChanged,
    required this.animeSharpenMode,
    required this.onAnimeSharpenChanged,
    required this.sleepTimerLabel,
    required this.onSleepTimerChanged,
    this.activeStream,
    this.localFileUri,
    this.onToggleWebView,
    this.onOpenExternal,
    this.onLoadExternalSubtitle,
    this.onEpisodeSelected,
  });

  final PlayerPanelType panel;
  final PlayerPlaybackState state;
  final PlayerMode mode;
  final MediaDetailBundle bundle;
  final VoidCallback onClose;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<double> onRateChanged;
  final ValueChanged<String> onAspectChanged;
  final ValueChanged<StreamCandidate> onStreamSelected;
  final ValueChanged<int> onVolumeBoostChanged;
  final ValueChanged<double> onAudioDelayChanged;
  final ValueChanged<double> onSubtitleDelayChanged;
  final ValueChanged<String> onAudioTrackChanged;
  final ValueChanged<String> onSubtitleTrackChanged;
  final String animeSharpenMode;
  final ValueChanged<String> onAnimeSharpenChanged;
  final String sleepTimerLabel;
  final ValueChanged<String> onSleepTimerChanged;
  final StreamCandidate? activeStream;
  final Uri? localFileUri;
  final ValueChanged<StreamCandidate>? onToggleWebView;
  final VoidCallback? onOpenExternal;
  final void Function(String pathOrUri, String title)? onLoadExternalSubtitle;
  final ValueChanged<EpisodeItem>? onEpisodeSelected;

  @override
  ConsumerState<PlayerSidePanel> createState() => _PlayerSidePanelState();
}

class _PlayerSidePanelState extends ConsumerState<PlayerSidePanel> {
  int _audioSubTab = 1; // 0: Audio, 1: Subtitles, 2: Script Jump
  int _localTab = 0; // 0: Audio & Boost, 1: Subtitles & Sync, 2: Script Jump
  String _qualityFilter = 'All';
  bool _animeDub = false;
  String? _loadedExternalSubName;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final panelWidth = (MediaQuery.sizeOf(context).width * 0.44).clamp(
      270.0,
      360.0,
    );

    return GlassContainer(
      width: panelWidth,
      borderRadius: BorderRadius.circular(tokens.radiusHero),
      fillColor: tokens.surfaceElevated.withValues(alpha: 0.84),
      padding: EdgeInsets.all(tokens.gutterMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _panelTitle(widget.panel),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.titleSection,
                ),
              ),
              GlassCircleButton(
                size: 36,
                icon: Icons.close_rounded,
                semanticLabel: 'Close panel',
                iconColor: tokens.heroTextPrimary,
                onTap: widget.onClose,
              ),
            ],
          ),
          SizedBox(height: tokens.gutterSm),
          Expanded(
            child: SingleChildScrollView(child: _buildPanelBody(context)),
          ),
        ],
      ),
    );
  }

  Widget _buildPanelBody(BuildContext context) {
    switch (widget.panel) {
      case PlayerPanelType.speedAspectSleep:
        return _buildSpeedAspectSleep(context);
      case PlayerPanelType.sources:
        return _buildSourcesPanel(context);
      case PlayerPanelType.audioSubsScript:
        return _buildAudioSubsScriptPanel(context);
      case PlayerPanelType.chapters:
        return _buildChaptersPanel(context);
      case PlayerPanelType.seriesEpisodes:
      case PlayerPanelType.animeEpisodes:
        return _buildEpisodesPanel(
          context,
          isAnime: widget.panel == PlayerPanelType.animeEpisodes,
        );
      case PlayerPanelType.animeAudioSubs:
        return _buildAnimeAudioSubsPanel(context);
      case PlayerPanelType.localBoostSync:
        return _buildLocalBoostSyncPanel(context);
    }
  }

  Widget _buildSpeedAspectSleep(BuildContext context) {
    final tokens = context.tokens;
    const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
    const aspects = ['Fit', 'Fill', '16:9', 'Stretch'];
    const sleepOptions = ['Off', '15m', '30m', 'End of Ep'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Playback Speed', style: tokens.titleCard),
        SizedBox(height: tokens.gutterXs),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: speeds.map((s) {
            final active = (widget.state.rate - s).abs() < 0.01;
            return ChoiceChip(
              label: Text('${s}x'),
              selected: active,
              selectedColor: tokens.accentPrimary,
              labelStyle: tokens.badgeMicro.copyWith(
                color: active ? tokens.onAccent : tokens.heroTextPrimary,
              ),
              onSelected: (_) => widget.onRateChanged(s),
            );
          }).toList(),
        ),
        SizedBox(height: tokens.gutterMd),
        Text('Aspect Ratio', style: tokens.titleCard),
        SizedBox(height: tokens.gutterXs),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: aspects.map((a) {
            final active = widget.state.aspectMode == a;
            return ChoiceChip(
              label: Text(a),
              selected: active,
              selectedColor: tokens.accentPrimary,
              labelStyle: tokens.badgeMicro.copyWith(
                color: active ? tokens.onAccent : tokens.heroTextPrimary,
              ),
              onSelected: (_) => widget.onAspectChanged(a),
            );
          }).toList(),
        ),
        SizedBox(height: tokens.gutterMd),
        Text('Sleep Timer', style: tokens.titleCard),
        SizedBox(height: tokens.gutterXs),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: sleepOptions.map((opt) {
            final active = widget.sleepTimerLabel == opt;
            return ChoiceChip(
              label: Text(opt),
              selected: active,
              selectedColor: tokens.accentPrimary,
              labelStyle: tokens.badgeMicro.copyWith(
                color: active ? tokens.onAccent : tokens.heroTextPrimary,
              ),
              onSelected: (_) => widget.onSleepTimerChanged(opt),
            );
          }).toList(),
        ),
        SizedBox(height: tokens.gutterMd),
        Text('Playback Telemetry', style: tokens.titleCard),
        SizedBox(height: tokens.gutterXs),
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(tokens.gutterSm),
          decoration: BoxDecoration(
            color: tokens.surfaceElevated.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(tokens.radiusSm),
            border: Border.all(color: tokens.borderHairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _telemetryRow(
                tokens,
                'Source',
                widget.localFileUri != null
                    ? 'Local Device (fd/file)'
                    : (widget.activeStream?.sourceName ?? 'Direct Stream'),
              ),
              _telemetryRow(
                tokens,
                'Tracks',
                '${widget.state.audioTracks.length} Audio · ${widget.state.subtitleTracks.length} Sub',
              ),
              _telemetryRow(
                tokens,
                'Chapters',
                '${widget.state.chapters.isNotEmpty ? widget.state.chapters.length : widget.bundle.chapters.length} embedded',
              ),
              _telemetryRow(
                tokens,
                'Audio Boost',
                '${widget.state.volumeBoostPercent}% · ${widget.state.rate}x',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _telemetryRow(PrisvaTokens tokens, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(
            label,
            style: tokens.metaLabel.copyWith(color: tokens.heroTextSecondary),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.badgeMicro.copyWith(color: tokens.heroTextPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSourcesPanel(BuildContext context) {
    final tokens = context.tokens;
    const filters = ['All', '4K', '1080p', '720p'];
    final filtered = widget.bundle.streams.where((s) {
      if (_qualityFilter == 'All') return true;
      final q = _qualityFilter.toLowerCase();
      return s.quality.toLowerCase().contains(q) ||
          s.label.toLowerCase().contains(q);
    }).toList();
    final playableStreams = filtered.where((s) => !s.isMagnet).toList();
    final targetStream =
        widget.activeStream ??
        (playableStreams.isNotEmpty
            ? playableStreams.first
            : (widget.bundle.streams.where((s) => !s.isMagnet).firstOrNull));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          children: filters.map((f) {
            final active = _qualityFilter == f;
            return ChoiceChip(
              label: Text(f),
              selected: active,
              selectedColor: tokens.accentPrimary,
              labelStyle: tokens.badgeMicro.copyWith(
                color: active ? tokens.onAccent : tokens.heroTextPrimary,
              ),
              onSelected: (_) => setState(() => _qualityFilter = f),
            );
          }).toList(),
        ),
        SizedBox(height: tokens.gutterSm),
        if (widget.bundle.streams.isEmpty)
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(tokens.gutterMd),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Text(
              'No playable stream mirrors resolved for this title. Check your add-on backend in Sources or open a local video in Offline.',
              style: tokens.metaLabel.copyWith(color: tokens.heroTextSecondary),
            ),
          )
        else if (filtered.isEmpty)
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(tokens.gutterMd),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No streams match $_qualityFilter (${widget.bundle.streams.length} available under All).',
                  style: tokens.metaLabel.copyWith(
                    color: tokens.heroTextSecondary,
                  ),
                ),
                SizedBox(height: tokens.gutterXs),
                TextButton(
                  onPressed: () => setState(() => _qualityFilter = 'All'),
                  child: Text(
                    'Show All Streams',
                    style: tokens.badgeMicro.copyWith(
                      color: tokens.accentPrimary,
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          ...playableStreams.map((s) {
            final isPlaying = widget.activeStream?.id == s.id;
            return Padding(
              padding: EdgeInsets.only(bottom: tokens.gutterXs),
              child: Material(
                color: isPlaying ? tokens.surfaceElevated : tokens.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusCard),
                  side: BorderSide(
                    color: isPlaying
                        ? tokens.accentPrimary
                        : tokens.borderHairline,
                    width: isPlaying ? 1.4 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  dense: true,
                  title: Text(
                    s.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.titleCard.copyWith(
                      color: tokens.heroTextPrimary,
                    ),
                  ),
                  subtitle: Text(
                    '${s.quality} · ${s.format.toUpperCase()} · ${s.sourceName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.badgeMicro.copyWith(
                      color: tokens.heroTextSecondary,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: s.latencyMs > 120
                              ? tokens.warning
                              : tokens.success,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isPlaying
                            ? '${s.latencyMs}ms · Playing'
                            : '${s.latencyMs}ms',
                        style: tokens.badgeMicro.copyWith(
                          color: isPlaying
                              ? tokens.success
                              : tokens.heroTextSecondary,
                        ),
                      ),
                    ],
                  ),
                  onTap: () => widget.onStreamSelected(s),
                ),
              ),
            );
          }),
        ],
        SizedBox(height: tokens.gutterSm),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  if (targetStream == null || widget.onToggleWebView == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'No stream URL available to load in WebView Mode.',
                        ),
                      ),
                    );
                    return;
                  }
                  widget.onToggleWebView!(targetStream);
                },
                icon: Icon(
                  Icons.language_rounded,
                  size: 16,
                  color: tokens.heroTextPrimary,
                ),
                label: Text(
                  'WebView Mode',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.badgeMicro.copyWith(
                    color: tokens.heroTextPrimary,
                  ),
                ),
              ),
            ),
            SizedBox(width: tokens.gutterXs),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  if (widget.onOpenExternal != null) {
                    widget.onOpenExternal!();
                    return;
                  }
                  final targetStr = targetStream != null
                      ? PrisvaSecurityGuard.validateMediaUri(
                          targetStream.url,
                          allowLocalNetwork: targetStream.allowLocalNetwork,
                        )?.toString()
                      : widget.localFileUri?.toString();
                  await LocalPlayerLauncher.openExternalUriString(
                    context,
                    targetStr ?? '',
                    title: widget.bundle.item.title,
                    headers: targetStream?.headers ?? const {},
                    allowLocalNetwork: targetStream?.allowLocalNetwork ?? false,
                  );
                },
                icon: Icon(
                  Icons.open_in_new_rounded,
                  size: 16,
                  color: tokens.heroTextPrimary,
                ),
                label: Text(
                  'Open in VLC',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.badgeMicro.copyWith(
                    color: tokens.heroTextPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAudioSubsScriptPanel(BuildContext context) {
    final tokens = context.tokens;
    const tabs = ['Audio', 'Subtitles', 'Script Jump'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          children: List.generate(tabs.length, (i) {
            final active = _audioSubTab == i;
            return ChoiceChip(
              label: Text(tabs[i]),
              selected: active,
              selectedColor: tokens.accentPrimary,
              labelStyle: tokens.badgeMicro.copyWith(
                color: active ? tokens.onAccent : tokens.heroTextPrimary,
              ),
              onSelected: (_) => setState(() => _audioSubTab = i),
            );
          }),
        ),
        SizedBox(height: tokens.gutterMd),
        if (_audioSubTab == 0) ...[
          if (widget.state.audioTracks.isEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: tokens.gutterSm),
              child: Text(
                'Using default audio track (no alternate embedded tracks detected).',
                style: tokens.metaLabel.copyWith(
                  color: tokens.heroTextSecondary,
                ),
              ),
            )
          else
            ...widget.state.audioTracks.map(
              (track) => _selectableTrackTile(
                context,
                id: track.id,
                title: track.label,
                selected: widget.state.activeAudioTrackId == track.id,
                onTap: () => widget.onAudioTrackChanged(track.id),
              ),
            ),
          SizedBox(height: tokens.gutterSm),
          Text(
            'Volume Boost (${widget.state.volumeBoostPercent}%)',
            style: tokens.titleCard,
          ),
          Slider(
            min: 100,
            max: 200,
            divisions: 10,
            value: widget.state.volumeBoostPercent.toDouble().clamp(100, 200),
            onChanged: (v) => widget.onVolumeBoostChanged(v.round()),
          ),
          _delayStepper(
            context,
            label: 'Audio Delay Sync',
            valueSec: widget.state.audioDelaySec,
            onChanged: widget.onAudioDelayChanged,
          ),
        ] else if (_audioSubTab == 1) ...[
          ...widget.state.subtitleTracks.map(
            (sub) => _selectableTrackTile(
              context,
              id: sub.id,
              title: sub.isExternal ? '${sub.label} (External)' : sub.label,
              selected: widget.state.activeSubtitleTrackId == sub.id,
              onTap: () => widget.onSubtitleTrackChanged(sub.id),
            ),
          ),
          _selectableTrackTile(
            context,
            id: 'sub-off',
            title: 'Off',
            selected: widget.state.activeSubtitleTrackId == 'sub-off',
            onTap: () => widget.onSubtitleTrackChanged('sub-off'),
          ),
          SizedBox(height: tokens.gutterSm),
          OutlinedButton.icon(
            icon: const Icon(Icons.upload_file_outlined, size: 16),
            label: Text(_loadedExternalSubName ?? '+ Load External .SRT/.ASS'),
            onPressed: _pickExternalSubtitle,
          ),
          SizedBox(height: tokens.gutterSm),
          _delayStepper(
            context,
            label: 'Subtitle Delay',
            valueSec: widget.state.subtitleDelaySec,
            onChanged: widget.onSubtitleDelayChanged,
          ),
        ] else
          _buildScriptJumpList(context),
      ],
    );
  }

  Widget _buildChaptersPanel(BuildContext context) {
    final tokens = context.tokens;
    final chapters = widget.state.chapters.isNotEmpty
        ? widget.state.chapters
        : widget.bundle.chapters;
    if (chapters.isEmpty) {
      return Text(
        'No embedded chapters found in this video.',
        style: tokens.metaLabel.copyWith(color: tokens.heroTextSecondary),
      );
    }
    return Column(
      children: chapters.map((ch) {
        final active =
            widget.state.position >= ch.timestamp &&
            (widget.state.position - ch.timestamp).inMinutes < 10;
        return Padding(
          padding: EdgeInsets.only(bottom: tokens.gutterXs),
          child: Material(
            color: active
                ? tokens.accentPrimary.withValues(alpha: 0.18)
                : tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              side: BorderSide(
                color: active ? tokens.accentPrimary : tokens.borderHairline,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              dense: true,
              title: Text(ch.title, style: tokens.titleCard),
              trailing: Text(ch.formattedTime(), style: tokens.metaLabel),
              onTap: () => widget.onSeek(ch.timestamp),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildEpisodesPanel(BuildContext context, {required bool isAnime}) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isAnime) ...[
          Row(
            children: [
              ChoiceChip(
                label: const Text('SUB'),
                selected: !_animeDub,
                selectedColor: tokens.accentPrimary,
                onSelected: (_) => setState(() => _animeDub = false),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('DUB'),
                selected: _animeDub,
                selectedColor: tokens.accentPrimary,
                onSelected: (_) => setState(() => _animeDub = true),
              ),
            ],
          ),
          SizedBox(height: tokens.gutterSm),
        ],
        ...widget.bundle.episodes
            .where((e) => e.isReleased())
            .map(
              (ep) => Padding(
                padding: EdgeInsets.only(bottom: tokens.gutterXs),
                child: Material(
                  color: tokens.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    side: BorderSide(color: tokens.borderHairline),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    dense: true,
                    title: Text(
                      'E${ep.episodeNumber.toString().padLeft(2, '0')} · ${ep.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.titleCard,
                    ),
                    subtitle: Row(
                      children: [
                        Text('${ep.runtimeMinutes}m', style: tokens.badgeMicro),
                        if (ep.isFiller) ...[
                          const SizedBox(width: 6),
                          Text(
                            'FILLER',
                            style: tokens.badgeMicro.copyWith(
                              color: tokens.warning,
                            ),
                          ),
                        ],
                      ],
                    ),
                    trailing: Icon(
                      ep.isWatched
                          ? Icons.check_circle_rounded
                          : Icons.play_arrow_rounded,
                      size: 18,
                      color: ep.isWatched
                          ? tokens.success
                          : tokens.accentPrimary,
                    ),
                    onTap: () {
                      if (widget.onEpisodeSelected != null) {
                        widget.onEpisodeSelected!(ep);
                      } else {
                        widget.onSeek(Duration.zero);
                      }
                    },
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildAnimeAudioSubsPanel(BuildContext context) {
    final tokens = context.tokens;
    const sharpenModes = ['Off', 'Fast', 'High'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Audio Tracks', style: tokens.titleCard),
        SizedBox(height: tokens.gutterXs),
        if (widget.state.audioTracks.isEmpty)
          Text(
            'Using default audio track.',
            style: tokens.metaLabel.copyWith(color: tokens.heroTextSecondary),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: widget.state.audioTracks
                .map(
                  (track) => ChoiceChip(
                    label: Text(track.label),
                    selected: widget.state.activeAudioTrackId == track.id,
                    selectedColor: tokens.accentPrimary,
                    onSelected: (_) => widget.onAudioTrackChanged(track.id),
                  ),
                )
                .toList(),
          ),
        SizedBox(height: tokens.gutterMd),
        Text('Subtitles (.ASS / .SRT)', style: tokens.titleCard),
        SizedBox(height: tokens.gutterXs),
        ...widget.state.subtitleTracks.map(
          (sub) => _selectableTrackTile(
            context,
            id: sub.id,
            title: sub.isExternal ? '${sub.label} (External)' : sub.label,
            selected: widget.state.activeSubtitleTrackId == sub.id,
            onTap: () => widget.onSubtitleTrackChanged(sub.id),
          ),
        ),
        _selectableTrackTile(
          context,
          id: 'sub-off',
          title: 'Off',
          selected: widget.state.activeSubtitleTrackId == 'sub-off',
          onTap: () => widget.onSubtitleTrackChanged('sub-off'),
        ),
        SizedBox(height: tokens.gutterXs),
        OutlinedButton.icon(
          icon: const Icon(Icons.upload_file_outlined, size: 16),
          label: Text(_loadedExternalSubName ?? '+ Load External .SRT/.ASS'),
          onPressed: _pickExternalSubtitle,
        ),
        SizedBox(height: tokens.gutterMd),
        Text('Anime4K Video Sharpen', style: tokens.titleCard),
        SizedBox(height: tokens.gutterXs),
        Wrap(
          spacing: 6,
          children: sharpenModes.map((m) {
            final active = widget.animeSharpenMode == m;
            return ChoiceChip(
              label: Text(m),
              selected: active,
              selectedColor: tokens.accentPrimary,
              onSelected: (_) => widget.onAnimeSharpenChanged(m),
            );
          }).toList(),
        ),
        SizedBox(height: tokens.gutterMd),
        Text('Script Jump (Dialogue)', style: tokens.titleCard),
        SizedBox(height: tokens.gutterXs),
        _buildScriptJumpList(context),
      ],
    );
  }

  Widget _buildLocalBoostSyncPanel(BuildContext context) {
    final tokens = context.tokens;
    const tabs = ['Audio & Boost', 'Subs & Sync', 'Script Jump'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          children: List.generate(tabs.length, (i) {
            final active = _localTab == i;
            return ChoiceChip(
              label: Text(tabs[i]),
              selected: active,
              selectedColor: tokens.accentPrimary,
              labelStyle: tokens.badgeMicro.copyWith(
                color: active ? tokens.onAccent : tokens.heroTextPrimary,
              ),
              onSelected: (_) => setState(() => _localTab = i),
            );
          }),
        ),
        SizedBox(height: tokens.gutterMd),
        if (_localTab == 0) ...[
          if (widget.state.audioTracks.isEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: tokens.gutterSm),
              child: Text(
                'Using default embedded audio track.',
                style: tokens.metaLabel.copyWith(
                  color: tokens.heroTextSecondary,
                ),
              ),
            )
          else
            ...widget.state.audioTracks.map(
              (track) => _selectableTrackTile(
                context,
                id: track.id,
                title: track.label,
                selected: widget.state.activeAudioTrackId == track.id,
                onTap: () => widget.onAudioTrackChanged(track.id),
              ),
            ),
          SizedBox(height: tokens.gutterSm),
          Text(
            'Volume Boost (${widget.state.volumeBoostPercent}%)',
            style: tokens.titleCard,
          ),
          Slider(
            min: 100,
            max: 200,
            divisions: 10,
            value: widget.state.volumeBoostPercent.toDouble().clamp(100, 200),
            onChanged: (v) => widget.onVolumeBoostChanged(v.round()),
          ),
          _delayStepper(
            context,
            label: 'Audio Delay Sync',
            valueSec: widget.state.audioDelaySec,
            onChanged: widget.onAudioDelayChanged,
          ),
        ] else if (_localTab == 1) ...[
          ...widget.state.subtitleTracks.map(
            (sub) => _selectableTrackTile(
              context,
              id: sub.id,
              title: sub.isExternal ? '${sub.label} (External)' : sub.label,
              selected: widget.state.activeSubtitleTrackId == sub.id,
              onTap: () => widget.onSubtitleTrackChanged(sub.id),
            ),
          ),
          _selectableTrackTile(
            context,
            id: 'sub-off',
            title: 'Off',
            selected: widget.state.activeSubtitleTrackId == 'sub-off',
            onTap: () => widget.onSubtitleTrackChanged('sub-off'),
          ),
          SizedBox(height: tokens.gutterSm),
          OutlinedButton.icon(
            icon: const Icon(Icons.upload_file_outlined, size: 16),
            label: Text(_loadedExternalSubName ?? '+ Load External .SRT/.ASS'),
            onPressed: _pickExternalSubtitle,
          ),
          SizedBox(height: tokens.gutterSm),
          _delayStepper(
            context,
            label: 'Subtitle Delay',
            valueSec: widget.state.subtitleDelaySec,
            onChanged: widget.onSubtitleDelayChanged,
          ),
        ] else
          _buildScriptJumpList(context),
      ],
    );
  }

  Widget _buildScriptJumpList(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      children: widget.bundle.dialogueLines.map((line) {
        return Padding(
          padding: EdgeInsets.only(bottom: tokens.gutterXs),
          child: Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              dense: true,
              leading: Text(
                line.formattedTime(),
                style: tokens.badgeMicro.copyWith(color: tokens.accentPrimary),
              ),
              title: Text(
                line.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
              ),
              onTap: () => widget.onSeek(line.timestamp),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _selectableTrackTile(
    BuildContext context, {
    required String id,
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.gutterXs),
      child: Material(
        color: selected
            ? tokens.accentPrimary.withValues(alpha: 0.16)
            : tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusCard),
          side: BorderSide(
            color: selected ? tokens.accentPrimary : tokens.borderHairline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          title: Text(title, style: tokens.titleCard),
          trailing: selected
              ? Icon(Icons.check_rounded, color: tokens.accentPrimary, size: 18)
              : null,
          onTap: onTap,
        ),
      ),
    );
  }

  Widget _delayStepper(
    BuildContext context, {
    required String label,
    required double valueSec,
    required ValueChanged<double> onChanged,
  }) {
    final tokens = context.tokens;
    return Row(
      children: [
        Expanded(child: Text(label, style: tokens.metaLabel)),
        TextButton(
          onPressed: () =>
              onChanged(double.parse((valueSec - 0.1).toStringAsFixed(1))),
          child: const Text('−0.1s'),
        ),
        Text(
          '${valueSec >= 0 ? '+' : ''}${valueSec.toStringAsFixed(1)}s',
          style: tokens.titleCard,
        ),
        TextButton(
          onPressed: () =>
              onChanged(double.parse((valueSec + 0.1).toStringAsFixed(1))),
          child: const Text('+0.1s'),
        ),
      ],
    );
  }

  Future<void> _pickExternalSubtitle() async {
    final allowed = await ref
        .read(prisvaPermissionServiceProvider)
        .ensurePermission(context, PrisvaPermissionScope.mediaStorage);
    if (!allowed || !mounted) return;
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['srt', 'ass', 'vtt'],
      );
      if (picked == null || !mounted) return;
      var subPath = picked.path?.trim() ?? '';
      if (subPath.isEmpty) {
        final bytes = await picked.readAsBytes();
        final tmpDir = await getTemporaryDirectory();
        final safeName = PrisvaSecurityGuard.sanitizeFileName(picked.name);
        final outFile = File('${tmpDir.path}/$safeName');
        await outFile.writeAsBytes(bytes, flush: true);
        subPath = outFile.path;
      }
      if (!mounted) return;
      setState(() => _loadedExternalSubName = picked.name);
      if (subPath.isNotEmpty) {
        widget.onLoadExternalSubtitle?.call(subPath, picked.name);
      }
    } catch (_) {
      // Safe fallback in headless test environments
    }
  }

  static String _panelTitle(PlayerPanelType panel) {
    switch (panel) {
      case PlayerPanelType.speedAspectSleep:
        return 'Playback & Aspect';
      case PlayerPanelType.sources:
        return 'Switch Source';
      case PlayerPanelType.audioSubsScript:
        return 'Audio, Subs & Script';
      case PlayerPanelType.chapters:
        return 'Chapters';
      case PlayerPanelType.seriesEpisodes:
      case PlayerPanelType.animeEpisodes:
        return 'Episodes';
      case PlayerPanelType.animeAudioSubs:
        return 'Audio, .ASS & Anime4K';
      case PlayerPanelType.localBoostSync:
        return 'Boost, Sync & .SRT';
    }
  }
}
