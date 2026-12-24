part of '../adaptive_player_screen.dart';

class PlayerLaunchRequest {
  const PlayerLaunchRequest({
    required this.mode,
    required this.item,
    required this.title,
    required this.bundle,
    this.episodeLabel,
    this.initialStream,
    this.localFileUri,
    this.externalSubtitles = const [],
    this.initialPosition,
    this.skipToEndPreview = false,
    this.seasonNumber = 1,
    this.episodeNumber = 1,
    this.isDub = false,
  });

  final PlayerMode mode;
  final MediaItem item;
  final String title;
  final MediaDetailBundle bundle;
  final String? episodeLabel;
  final StreamCandidate? initialStream;
  final Uri? localFileUri;
  final List<SubtitleOption> externalSubtitles;
  final Duration? initialPosition;
  final bool skipToEndPreview;
  final int seasonNumber;
  final int episodeNumber;
  final bool isDub;
}

const _playerHudFill = Color(0xBD141418);

extension _PlayerHudBars on _AdaptivePlayerScreenState {
  Widget _buildTopBar(BuildContext context, PlayerMode mode, bool isLocal) {
    final tokens = context.tokens;
    final badge = isLocal
        ? 'LOCAL · MKV · HEVC'
        : (mode == PlayerMode.anime ? 'SUB · 1080p' : '4K HDR');

    return Row(
      children: [
        GlassCircleButton(
          size: 44,
          icon: Icons.arrow_back_ios_new_rounded,
          semanticLabel: 'Exit player',
          iconColor: tokens.heroTextPrimary,
          fillColor: _playerHudFill,
          onTap: _exitPlayer,
        ),
        SizedBox(width: tokens.gutterSm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                (_currentEpisodeLabel ?? widget.request.episodeLabel) != null
                    ? '${widget.request.title} · ${_currentEpisodeLabel ?? widget.request.episodeLabel}'
                    : widget.request.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.titleCard.copyWith(color: tokens.heroTextPrimary),
              ),
              Text(
                badge,
                style: tokens.badgeMicro.copyWith(
                  color: tokens.heroTextSecondary,
                ),
              ),
            ],
          ),
        ),
        GlassCircleButton(
          size: 42,
          icon: _videoZoomScale > 1.02 || _state.aspectMode == 'Fill'
              ? Icons.fit_screen_rounded
              : Icons.zoom_out_map_rounded,
          semanticLabel: 'Cycle zoom mode',
          iconColor: tokens.heroTextPrimary,
          fillColor: _playerHudFill,
          onTap: _cycleZoomOrReset,
        ),
        SizedBox(width: tokens.gutterXs),
        GlassCircleButton(
          size: 42,
          icon: Icons.lock_outline_rounded,
          semanticLabel: 'Lock controls',
          iconColor: tokens.heroTextPrimary,
          fillColor: _playerHudFill,
          onTap: () => _mutate(() {
            _screenLocked = true;
            _openPanel = null;
          }),
        ),
        if (!isLocal) ...[
          SizedBox(width: tokens.gutterXs),
          GlassCircleButton(
            size: 42,
            icon: Icons.dns_outlined,
            semanticLabel: 'Sources',
            iconColor: tokens.heroTextPrimary,
            fillColor: _playerHudFill,
            onTap: () => _mutate(() => _openPanel = PlayerPanelType.sources),
          ),
        ],
        if (mode == PlayerMode.anime) ...[
          SizedBox(width: tokens.gutterXs),
          GlassCircleButton(
            size: 42,
            icon: Icons.auto_fix_high_outlined,
            semanticLabel: 'Anime4K Sharpen',
            iconColor: tokens.heroTextPrimary,
            fillColor: _playerHudFill,
            onTap: () =>
                _mutate(() => _openPanel = PlayerPanelType.animeAudioSubs),
          ),
        ],
      ],
    );
  }

  Widget _buildCenterCluster(
    BuildContext context,
    int skipSec,
    bool isSeriesOrAnime,
  ) {
    final tokens = context.tokens;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        GlassCircleButton(
          size: 50,
          icon: Icons.replay_10_rounded,
          semanticLabel: 'Rewind $skipSec seconds',
          iconColor: tokens.heroTextPrimary,
          fillColor: _playerHudFill,
          onTap: () {
            _engine.seek(_state.position - Duration(seconds: skipSec));
            _resetAutoHideTimer();
          },
        ),
        SizedBox(width: tokens.gutterXl),
        GlassCircleButton(
          size: 62,
          icon: _state.isPlaying
              ? Icons.pause_rounded
              : Icons.play_arrow_rounded,
          semanticLabel: _state.isPlaying ? 'Pause' : 'Play',
          iconColor: tokens.heroTextPrimary,
          fillColor: _playerHudFill,
          onTap: () {
            _engine.playOrPause();
            _resetAutoHideTimer();
          },
        ),
        SizedBox(width: tokens.gutterXl),
        GlassCircleButton(
          size: 50,
          icon: Icons.forward_10_rounded,
          semanticLabel: 'Forward $skipSec seconds',
          iconColor: tokens.heroTextPrimary,
          fillColor: _playerHudFill,
          onTap: () {
            _engine.seek(_state.position + Duration(seconds: skipSec));
            _resetAutoHideTimer();
          },
        ),
      ],
    );
  }

  Widget _buildBottomBar(
    BuildContext context,
    PlayerMode mode,
    bool isSeriesOrAnime,
    bool isLocal,
  ) {
    final tokens = context.tokens;
    final totalMs = _state.duration.inMilliseconds.clamp(1, 100000000);
    final curMs = _state.position.inMilliseconds.clamp(0, totalMs);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(
              _fmtDuration(_state.position),
              style: tokens.badgeMicro.copyWith(color: tokens.heroTextPrimary),
            ),
            Expanded(
              child: Slider(
                value: curMs.toDouble(),
                max: totalMs.toDouble(),
                activeColor: tokens.accentPrimary,
                inactiveColor: tokens.heroTextSecondary.withValues(alpha: 0.35),
                onChanged: (v) =>
                    _engine.seek(Duration(milliseconds: v.round())),
              ),
            ),
            Text(
              _fmtDuration(_state.duration),
              style: tokens.badgeMicro.copyWith(
                color: tokens.heroTextSecondary,
              ),
            ),
          ],
        ),
        MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: PrisvaLayout.clampedChromeTextScaler(context)),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (isSeriesOrAnime) ...[
                  _hudPill(
                    context,
                    label: 'Episodes',
                    onTap: () => _mutate(
                      () => _openPanel = mode == PlayerMode.anime
                          ? PlayerPanelType.animeEpisodes
                          : PlayerPanelType.seriesEpisodes,
                    ),
                  ),
                  _hudPill(
                    context,
                    label: 'Next Ep ⏭',
                    onTap: () => _mutate(() => _showNextEpisodeCard = true),
                  ),
                ],
                _hudPill(
                  context,
                  label: isLocal
                      ? 'Audio & Subs (+ .SRT)'
                      : 'Audio & Subtitles',
                  onTap: () => _mutate(
                    () => _openPanel = mode == PlayerMode.anime
                        ? PlayerPanelType.animeAudioSubs
                        : (isLocal
                              ? PlayerPanelType.localBoostSync
                              : PlayerPanelType.audioSubsScript),
                  ),
                ),
                _hudPill(
                  context,
                  label: 'Boost ${_state.volumeBoostPercent}%',
                  onTap: () => _mutate(
                    () => _openPanel = isLocal
                        ? PlayerPanelType.localBoostSync
                        : PlayerPanelType.audioSubsScript,
                  ),
                ),
                if (mode == PlayerMode.movie)
                  _hudPill(
                    context,
                    label: 'Chapters',
                    onTap: () =>
                        _mutate(() => _openPanel = PlayerPanelType.chapters),
                  ),
                _hudPill(
                  context,
                  label: 'Speed ${_state.rate}x',
                  onTap: () => _mutate(
                    () => _openPanel = PlayerPanelType.speedAspectSleep,
                  ),
                ),
                _hudPill(
                  context,
                  label: _videoZoomScale > 1.02
                      ? 'Zoom: ${(_videoZoomScale * 100).round()}%'
                      : 'Aspect: ${_state.aspectMode}',
                  onTap: () => _mutate(
                    () => _openPanel = PlayerPanelType.speedAspectSleep,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _hudPill(
    BuildContext context, {
    required String label,
    required VoidCallback onTap,
  }) {
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.only(right: tokens.gutterSm),
      child: GestureDetector(
        onTap: () {
          _mutate(() => _hideHudTimer?.cancel());
          onTap();
        },
        child: GlassContainer(
          fillColor: _playerHudFill,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          padding: EdgeInsets.symmetric(
            horizontal: tokens.gutterMd,
            vertical: 8,
          ),
          child: Text(
            label,
            style: tokens.metaLabel.copyWith(color: tokens.heroTextPrimary),
          ),
        ),
      ),
    );
  }
}

BoxFit _mapBoxFit(String mode) {
  switch (mode) {
    case 'Fill':
      return BoxFit.cover;
    case 'Stretch':
      return BoxFit.fill;
    default:
      return BoxFit.contain;
  }
}

String _fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}
