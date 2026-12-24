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
            ClipRect(
              child: Transform.scale(
                scale: _videoZoomScale,
                alignment: Alignment.center,
                child: _engine.buildVideoSurface(
                  fit: _mapBoxFit(_state.aspectMode),
                ),
              ),
            ),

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
                          (_currentEpisodeLabel ??
                                      widget.request.episodeLabel) !=
                                  null
                              ? '${widget.request.title} · ${_currentEpisodeLabel ?? widget.request.episodeLabel}'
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

          // Gesture Layer (Pinch-to-Zoom + Tap to toggle HUD, Double-tap skip, Drag Brightness/Vol/Seek)
          if (_activeEmbedUri == null)
            Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (e) {
                _activePointers[e.pointer] = e.position;
                if (_activePointers.length == 2) {
                  final pts = _activePointers.values.toList();
                  _pinchStartDistance = (pts[0] - pts[1]).distance;
                  _pinchStartScale = _videoZoomScale;
                }
              },
              onPointerMove: (e) {
                if (!_activePointers.containsKey(e.pointer)) return;
                _activePointers[e.pointer] = e.position;
                if (_screenLocked || _activePointers.length != 2) return;
                final startDist = _pinchStartDistance;
                if (startDist == null || startDist < 12) return;
                final pts = _activePointers.values.toList();
                final curDist = (pts[0] - pts[1]).distance;
                final raw = (_pinchStartScale * (curDist / startDist)).clamp(
                  1.0,
                  2.8,
                );
                final snapped = raw < 1.04 ? 1.0 : raw;
                _mutate(() {
                  _videoZoomScale = snapped;
                  _gestureFeedback = snapped <= 1.01
                      ? 'Zoom: Fit'
                      : 'Zoom ${(snapped * 100).round()}%';
                });
              },
              onPointerUp: (e) {
                _activePointers.remove(e.pointer);
                if (_activePointers.length < 2) {
                  _pinchStartDistance = null;
                  if (_gestureFeedback != null &&
                      _gestureFeedback!.startsWith('Zoom')) {
                    _mutate(() => _gestureFeedback = null);
                  }
                }
              },
              onPointerCancel: (e) {
                _activePointers.remove(e.pointer);
                if (_activePointers.length < 2) {
                  _pinchStartDistance = null;
                  if (_gestureFeedback != null &&
                      _gestureFeedback!.startsWith('Zoom')) {
                    _mutate(() => _gestureFeedback = null);
                  }
                }
              },
              child: GestureDetector(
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
                  if (_screenLocked || _activePointers.length >= 2) return;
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
                  if (_screenLocked || _activePointers.length >= 2) return;
                  final width = MediaQuery.sizeOf(context).width;
                  final delta = -details.delta.dy / 220;
                  if (details.localPosition.dx < width * 0.5) {
                    final nextB = (_brightnessLevel + delta).clamp(0.02, 1.0);
                    _mutate(() {
                      _brightnessLevel = nextB;
                      _gestureFeedback = 'Brightness ${(nextB * 100).round()}%';
                    });
                    unawaited(_device.setAppBrightness(nextB));
                  } else {
                    final nextV = (_volumeLevel + delta).clamp(0.0, 1.0);
                    _mutate(() {
                      _volumeLevel = nextV;
                      _gestureFeedback = 'Volume ${(nextV * 100).round()}%';
                    });
                    unawaited(_device.setVolume(nextV));
                  }
                },
                onVerticalDragEnd: (_) =>
                    _mutate(() => _gestureFeedback = null),
                onHorizontalDragStart: (_) {
                  if (_screenLocked || _activePointers.length >= 2) return;
                  _horizontalSeekStart = _state.position;
                  _horizontalSeekTarget = _state.position;
                },
                onHorizontalDragUpdate: (details) {
                  if (_screenLocked ||
                      _activePointers.length >= 2 ||
                      _horizontalSeekTarget == null) {
                    return;
                  }
                  final width = MediaQuery.sizeOf(context).width
                      .clamp(200.0, 4000.0);
                  final deltaMs = ((details.delta.dx / width) * 90000).round();
                  final maxDur = _state.duration > Duration.zero
                      ? _state.duration
                      : const Duration(hours: 4);
                  final rawNext =
                      _horizontalSeekTarget! + Duration(milliseconds: deltaMs);
                  final clamped = rawNext < Duration.zero
                      ? Duration.zero
                      : (rawNext > maxDur ? maxDur : rawNext);
                  _horizontalSeekTarget = clamped;
                  final diffSec =
                      (clamped - (_horizontalSeekStart ?? _state.position))
                          .inSeconds;
                  final sign = diffSec >= 0 ? '+' : '-';
                  _mutate(() {
                    _gestureFeedback =
                        '${_fmtDuration(clamped)} ($sign${diffSec.abs()}s)';
                  });
                },
                onHorizontalDragEnd: (_) {
                  final target = _horizontalSeekTarget;
                  _horizontalSeekStart = null;
                  _horizontalSeekTarget = null;
                  if (target != null && !_screenLocked) {
                    unawaited(_engine.seek(target));
                  }
                  _mutate(() => _gestureFeedback = null);
                },
              ),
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
          else if (_activeEmbedUri == null &&
              _state.isBuffering &&
              _showBufferingIndicator &&
              !isLocal)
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
                          'Buffering · ${_activeStream?.quality ?? 'Auto'}',
                          style: tokens.metaLabel.copyWith(
                            color: tokens.heroTextPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_showBufferingRecovery) ...[
                    SizedBox(height: tokens.gutterMd),
                    GlassPillButton(
                      label: 'Choose lower quality or another source ›',
                      minHeight: 40,
                      onTap: () =>
                          _mutate(() => _openPanel = PlayerPanelType.sources),
                    ),
                  ],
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
                      _buildSmartSkipPill(mode),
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
                  onAnimeSharpenChanged: (m) {
                    _mutate(() => _animeSharpen = m);
                    unawaited(_engine.setSharpenMode(m));
                  },
                  sleepTimerLabel: _sleepTimer,
                  onSleepTimerChanged: _setSleepTimer,
                  activeStream: _activeStream,
                  localFileUri: widget.request.localFileUri,
                  onToggleWebView: _switchToWebViewStream,
                  onOpenExternal: _openExternalPlayer,
                  onLoadExternalSubtitle: (pathOrUri, name) =>
                      unawaited(_loadExternalSubtitle(pathOrUri, name)),
                  onEpisodeSelected: (ep) => unawaited(_switchEpisode(ep)),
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
                              final nextEp = widget.request.bundle.episodes
                                  .where(
                                    (e) =>
                                        e.isReleased() &&
                                        (e.seasonNumber > _currentSeason ||
                                            (e.seasonNumber == _currentSeason &&
                                                e.episodeNumber >
                                                    _currentEpisode)),
                                  )
                                  .firstOrNull;
                              if (nextEp != null) {
                                unawaited(_switchEpisode(nextEp));
                              } else {
                                _engine.seek(Duration.zero);
                                _mutate(() => _showNextEpisodeCard = false);
                              }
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

  Widget _buildSmartSkipPill(PlayerMode mode) {
    final chapters = _state.chapters.isNotEmpty
        ? _state.chapters
        : widget.request.bundle.chapters;
    final pos = _state.position;
    final skipPattern = RegExp(
      r'\b(intro|opening|op|outro|ending|ed|credits|recap)\b',
      caseSensitive: false,
    );

    String? label;
    Duration? target;
    for (var i = 0; i < chapters.length; i++) {
      final ch = chapters[i];
      final nextStart = i + 1 < chapters.length
          ? chapters[i + 1].timestamp
          : _state.duration;
      if (pos >= ch.timestamp &&
          pos < nextStart &&
          nextStart > ch.timestamp &&
          skipPattern.hasMatch(ch.title)) {
        label = 'Skip ${ch.title} ›';
        target = nextStart;
        break;
      }
    }

    if (target == null) {
      label = mode == PlayerMode.anime ? 'Skip OP (+85s) ›' : 'Skip Intro ›';
      target = pos + const Duration(seconds: 85);
    }

    final seekTo = target;
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: EdgeInsets.only(bottom: context.tokens.gutterSm),
        child: GlassPillButton(
          label:
              label ??
              (mode == PlayerMode.anime ? 'Skip OP (+85s) ›' : 'Skip Intro ›'),
          isPrimary: true,
          minHeight: 40,
          horizontalPadding: 14,
          onTap: () => _engine.seek(seekTo),
        ),
      ),
    );
  }
}
