part of '../adaptive_player_screen.dart';

extension _PlayerStageOverlay on _AdaptivePlayerScreenState {
  Widget _buildPlayerStage(
    BuildContext context,
    PrisvaTokens tokens,
    int skipSec,
    PlayerMode mode,
    bool isSeriesOrAnime,
    bool isLocal,
  ) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_activeEmbedUri != null)
            ref.watch(embedWebViewBuilderProvider)(
              context,
              embedUri: _activeEmbedUri!,
              onProgress: (pos, dur) {
                _embedPosition = pos;
                _embedDuration = dur;
              },
              onEnded: () {
                if (mounted && isSeriesOrAnime) {
                  _mutate(() => _showNextEpisodeCard = true);
                }
              },
              onError: (msg) {
                if (mounted) _mutate(() => _embedError = msg);
              },
            )
          else
            _engine.buildVideoSurface(fit: _mapBoxFit(_state.aspectMode)),

          if (_activeEmbedUri != null && _embedError != null)
            Center(
              child: GlassContainer(
                borderRadius: BorderRadius.circular(tokens.radiusSheet),
                padding: EdgeInsets.all(tokens.gutterLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _embedError!,
                      textAlign: TextAlign.center,
                      style: tokens.metaLabel.copyWith(
                        color: tokens.heroTextPrimary,
                      ),
                    ),
                    SizedBox(height: tokens.gutterSm),
                    Wrap(
                      spacing: tokens.gutterSm,
                      runSpacing: tokens.gutterXs,
                      alignment: WrapAlignment.center,
                      children: [
                        GlassPillButton(
                          label: 'Switch Mirror',
                          isPrimary: true,
                          minHeight: 38,
                          onTap: () => _mutate(() {
                            _embedError = null;
                            _openPanel = PlayerPanelType.sources;
                          }),
                        ),
                        GlassPillButton(
                          label: 'Open in VLC',
                          minHeight: 38,
                          onTap: _openExternalPlayer,
                        ),
                        GlassPillButton(
                          label: 'Downloads',
                          minHeight: 38,
                          onTap: () => showDownloadOptionsSheet(
                            context,
                            item: widget.request.item,
                            streams: _liveStreams,
                            episodeLabel: widget.request.episodeLabel,
                            seasonNumber: widget.request.seasonNumber,
                            episodeNumber: widget.request.episodeNumber,
                            isDub: widget.request.isDub,
                          ),
                        ),
                        if (widget.request.bundle.trailerYouTubeId != null)
                          GlassPillButton(
                            label: 'Trailer',
                            minHeight: 38,
                            onTap: () => showInAppTrailerSheet(
                              context,
                              item: widget.request.item,
                              youtubeId: widget.request.bundle.trailerYouTubeId,
                              trailerTitle: widget.request.bundle.trailerTitle,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          if (_activeEmbedUri != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.gutterMd,
                    vertical: tokens.gutterSm,
                  ),
                  child: Row(
                    children: [
                      GlassCircleButton(
                        size: 40,
                        icon: Icons.arrow_back_ios_new_rounded,
                        semanticLabel: 'Exit player',
                        iconColor: tokens.heroTextPrimary,
                        fillColor: _playerHudFill,
                        onTap: _exitPlayer,
                      ),
                      SizedBox(width: tokens.gutterSm),
                      Expanded(
                        child: Text(
                          widget.request.episodeLabel != null
                              ? '${widget.request.title} · ${widget.request.episodeLabel}'
                              : widget.request.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.titleCard.copyWith(
                            color: tokens.heroTextPrimary,
                          ),
                        ),
                      ),
                      GlassPillButton(
                        label: _activeStream?.sourceName ?? 'Sources',
                        icon: Icons.dns_outlined,
                        minHeight: 36,
                        horizontalPadding: 12,
                        onTap: () =>
                            _mutate(() => _openPanel = PlayerPanelType.sources),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Gesture Layer (Tap to toggle HUD, Double-tap skip, Drag Brightness/Vol/Seek)
          if (_activeEmbedUri == null)
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                _mutate(() {
                  if (_screenLocked) {
                    _hudVisible = !_hudVisible;
                  } else if (_openPanel != null) {
                    _openPanel = null;
                  } else {
                    _hudVisible = !_hudVisible;
                    _resetAutoHideTimer();
                  }
                });
              },
              onDoubleTapDown: (details) {
                if (_screenLocked) return;
                final width = MediaQuery.sizeOf(context).width;
                final isLeft = details.localPosition.dx < width * 0.5;
                final delta = Duration(seconds: isLeft ? -skipSec : skipSec);
                _engine.seek(_state.position + delta);
                _mutate(() {
                  _gestureFeedback = isLeft ? '-${skipSec}s' : '+${skipSec}s';
                });
                _resetAutoHideTimer();
              },
              onVerticalDragUpdate: (details) {
                if (_screenLocked) return;
                final width = MediaQuery.sizeOf(context).width;
                final delta = -details.delta.dy / 220;
                _mutate(() {
                  if (details.localPosition.dx < width * 0.5) {
                    _brightnessLevel = (_brightnessLevel + delta).clamp(
                      0.0,
                      1.0,
                    );
                    _gestureFeedback =
                        'Brightness ${(_brightnessLevel * 100).round()}%';
                  } else {
                    _volumeLevel = (_volumeLevel + delta).clamp(0.0, 1.0);
                    _gestureFeedback =
                        'Volume ${(_volumeLevel * 100).round()}%';
                  }
                });
              },
              onVerticalDragEnd: (_) => _mutate(() => _gestureFeedback = null),
            ),

          if (_gestureFeedback != null)
            Center(
              child: GlassContainer(
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.gutterLg,
                  vertical: tokens.gutterSm,
                ),
                child: Text(
                  _gestureFeedback!,
                  style: tokens.titleSection.copyWith(
                    color: tokens.heroTextPrimary,
                  ),
                ),
              ),
            ),

          if (_activeEmbedUri == null &&
              (_noStreamFound || _state.hasError) &&
              !isLocal)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: GlassContainer(
                  borderRadius: BorderRadius.circular(tokens.radiusSheet),
                  padding: EdgeInsets.all(tokens.gutterLg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.wifi_off_rounded,
                        color: tokens.danger,
                        size: 36,
                      ),
                      SizedBox(height: tokens.gutterSm),
                      Text(
                        _noStreamFound
                            ? 'No direct stream returned by your active sources.\nConfigure a resolved stream addon (Sources → Manage Sources) or try another mirror.'
                            : ((_state.errorMessage ?? '')
                                      .toLowerCase()
                                      .contains('format')
                                  ? 'Failed to recognize media format (this URL may be an HTML player page or an unplayable manifest). Try WebView Mode, Switch Mirror, or Open in VLC.'
                                  : (_state.errorMessage ??
                                        'Unable to play this media stream.')),
                        textAlign: TextAlign.center,
                        style: tokens.metaLabel.copyWith(
                          color: tokens.heroTextPrimary,
                        ),
                      ),
                      SizedBox(height: tokens.gutterMd),
                      Wrap(
                        spacing: tokens.gutterSm,
                        runSpacing: tokens.gutterXs,
                        alignment: WrapAlignment.center,
                        children: [
                          GlassPillButton(
                            label: 'Switch Mirror',
                            isPrimary: true,
                            minHeight: 38,
                            onTap: () => _mutate(
                              () => _openPanel = PlayerPanelType.sources,
                            ),
                          ),
                          if (_activeStream != null)
                            GlassPillButton(
                              label: 'WebView Mode',
                              minHeight: 38,
                              onTap: () =>
                                  _switchToWebViewStream(_activeStream!),
                            ),
                          if (_activeStream != null)
                            GlassPillButton(
                              label: 'Open in VLC',
                              minHeight: 38,
                              onTap: _openExternalPlayer,
                            ),
                          GlassPillButton(
                            label: 'Go Back',
                            minHeight: 38,
                            onTap: _exitPlayer,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (_activeEmbedUri == null && _state.isBuffering && !isLocal)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GlassContainer(
                    borderRadius: BorderRadius.circular(tokens.radiusSheet),
                    padding: EdgeInsets.all(tokens.gutterLg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: tokens.accentPrimary),
                        SizedBox(height: tokens.gutterSm),
                        Text(
                          'Buffering · ${widget.request.initialStream?.quality ?? '1080p'}',
                          style: tokens.metaLabel.copyWith(
                            color: tokens.heroTextPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: tokens.gutterMd),
                  GlassPillButton(
                    label: 'Slow source? Switch Mirror ›',
                    minHeight: 40,
                    onTap: () =>
                        _mutate(() => _openPanel = PlayerPanelType.sources),
                  ),
                ],
              ),
            ),

          // Screen Locked Minimal Pill
          if (_screenLocked && _hudVisible)
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: EdgeInsets.only(bottom: tokens.gutterXl),
                child: GlassPillButton(
                  icon: Icons.lock_open_rounded,
                  label: 'Screen Locked · Tap to Unlock',
                  onTap: () => _mutate(() {
                    _screenLocked = false;
                    _hudVisible = true;
                    _resetAutoHideTimer();
                  }),
                ),
              ),
            ),

          // Main Minimal iOS 26 Liquid Glass HUD
          if (_activeEmbedUri == null && !_screenLocked && _hudVisible)
            SafeArea(
              child: Padding(
                padding: EdgeInsets.all(tokens.gutterMd),
                child: Column(
                  children: [
                    _buildTopBar(context, mode, isLocal),
                    const Spacer(),
                    if (_openPanel == null)
                      _buildCenterCluster(context, skipSec, isSeriesOrAnime),
                    const Spacer(),
                    if (isSeriesOrAnime && _openPanel == null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: EdgeInsets.only(bottom: tokens.gutterSm),
                          child: GlassPillButton(
                            label: mode == PlayerMode.anime
                                ? 'Skip OP (+85s) ›'
                                : 'Skip Intro ›',
                            isPrimary: true,
                            minHeight: 40,
                            horizontalPadding: 14,
                            onTap: () {
                              _engine.seek(
                                _state.position + const Duration(seconds: 85),
                              );
                            },
                          ),
                        ),
                      ),
                    _buildBottomBar(context, mode, isSeriesOrAnime, isLocal),
                  ],
                ),
              ),
            ),

          // Right-Anchored Slide-Over Glass Side Panel (`PS1`–`PS8`)
          if (_openPanel != null && !_screenLocked)
            Positioned(
              top: tokens.gutterMd,
              bottom: tokens.gutterMd,
              right: tokens.gutterMd,
              child: SafeArea(
                child: PlayerSidePanel(
                  panel: _openPanel!,
                  state: _state,
                  mode: mode,
                  bundle: widget.request.bundle.copyWith(streams: _liveStreams),
                  onClose: () => _mutate(() => _openPanel = null),
                  onSeek: (pos) => _engine.seek(pos),
                  onRateChanged: (r) => _engine.setRate(r),
                  onAspectChanged: (a) => _engine.setAspectMode(a),
                  onStreamSelected: (s) =>
                      _switchToStreamCandidate(s, isAutoFailover: false),
                  onVolumeBoostChanged: (p) => _engine.setVolumeBoost(p),
                  onAudioDelayChanged: (d) => _engine.setAudioDelay(d),
                  onSubtitleDelayChanged: (d) => _engine.setSubtitleDelay(d),
                  onAudioTrackChanged: (id) => _engine.selectAudioTrack(id),
                  onSubtitleTrackChanged: (id) =>
                      _engine.selectSubtitleTrack(id),
                  animeSharpenMode: _animeSharpen,
                  onAnimeSharpenChanged: (m) =>
                      _mutate(() => _animeSharpen = m),
                  sleepTimerLabel: _sleepTimer,
                  onSleepTimerChanged: (t) => _mutate(() => _sleepTimer = t),
                  activeStream: _activeStream,
                  localFileUri: widget.request.localFileUri,
                  onToggleWebView: _switchToWebViewStream,
                  onOpenExternal: _openExternalPlayer,
                ),
              ),
            ),

          // Next Episode Auto-Play Card
          if (_showNextEpisodeCard && isSeriesOrAnime && _openPanel == null)
            Positioned(
              right: tokens.gutterLg,
              bottom: 92,
              child: GlassContainer(
                width: 260,
                borderRadius: BorderRadius.circular(tokens.radiusSheet),
                padding: EdgeInsets.all(tokens.gutterMd),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Up Next · Next Episode',
                      style: tokens.titleCard.copyWith(
                        color: tokens.heroTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: GlassPillButton(
                            label: 'Play Now',
                            icon: Icons.play_arrow_rounded,
                            isPrimary: true,
                            minHeight: 38,
                            horizontalPadding: 10,
                            onTap: () {
                              _engine.seek(Duration.zero);
                              _mutate(() => _showNextEpisodeCard = false);
                            },
                          ),
                        ),
                        SizedBox(width: tokens.gutterXs),
                        TextButton(
                          onPressed: () =>
                              _mutate(() => _showNextEpisodeCard = false),
                          child: Text(
                            'Cancel',
                            style: tokens.metaLabel.copyWith(
                              color: tokens.heroTextSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
