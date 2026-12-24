import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show immutable;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/data/metadata/anilist_jikan_service.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

enum TrailerPlaybackSource { nativeStream, youtubeEmbed, unavailable }

@immutable
class TrailerResolutionResult {
  const TrailerResolutionResult({
    this.youtubeId,
    this.title,
    this.muxedStreamUri,
    this.previewVideoUri,
    this.source = TrailerPlaybackSource.unavailable,
  });

  final String? youtubeId;
  final String? title;
  final Uri? muxedStreamUri;
  final Uri? previewVideoUri;
  final TrailerPlaybackSource source;

  bool get hasPlayableNativeStream => muxedStreamUri != null;
  bool get hasAnyPlayback =>
      muxedStreamUri != null ||
      (youtubeId != null && source == TrailerPlaybackSource.youtubeEmbed);
}

/// Abstracted trailer resolver supporting lazy TMDB/AniList ID resolution and
/// direct native stream extraction via `youtube_explode_dart` for `media_kit`.
abstract class TrailerResolverService {
  Future<TrailerResolutionResult> resolveForItem(
    MediaItem item, {
    String? preferredYoutubeId,
    String? preferredTitle,
    bool previewOnly = false,
  });
}

class LiveTrailerResolverService implements TrailerResolverService {
  LiveTrailerResolverService(this._ref);

  final Ref _ref;

  final Map<String, ({String? youtubeId, String? title, DateTime expiresAt})>
  _idCache = {};
  final Map<String, ({Uri? muxed, Uri? preview, DateTime expiresAt})>
  _streamCache = {};
  YoutubeExplode? _yt;

  YoutubeExplode get _client => _yt ??= YoutubeExplode();

  void dispose() {
    _yt?.close();
    _yt = null;
  }

  static const Duration _idTtl = Duration(minutes: 30);
  static const Duration _streamTtl = Duration(minutes: 15);

  @override
  Future<TrailerResolutionResult> resolveForItem(
    MediaItem item, {
    String? preferredYoutubeId,
    String? preferredTitle,
    bool previewOnly = false,
  }) async {
    var safeYtId = PrisvaSecurityGuard.sanitizeYouTubeId(
      preferredYoutubeId ?? item.trailerKey,
    );
    var resolvedTitle = preferredTitle?.trim();

    if (safeYtId == null) {
      final cachedId = _idCache[item.id];
      if (cachedId != null && cachedId.expiresAt.isAfter(DateTime.now())) {
        safeYtId = cachedId.youtubeId;
        resolvedTitle ??= cachedId.title;
      } else {
        final fetched = await _lookupYoutubeId(item);
        safeYtId = fetched.youtubeId;
        resolvedTitle ??= fetched.title;
        _idCache[item.id] = (
          youtubeId: safeYtId,
          title: resolvedTitle,
          expiresAt: DateTime.now().add(_idTtl),
        );
      }
    }

    if (safeYtId == null) {
      return TrailerResolutionResult(
        title: resolvedTitle ?? '${item.title} · Official Preview',
        source: TrailerPlaybackSource.unavailable,
      );
    }

    final cachedStream = _streamCache[safeYtId];
    if (cachedStream != null &&
        cachedStream.expiresAt.isAfter(DateTime.now())) {
      final uri = previewOnly
          ? (cachedStream.preview ?? cachedStream.muxed)
          : cachedStream.muxed;
      return TrailerResolutionResult(
        youtubeId: safeYtId,
        title: resolvedTitle ?? '${item.title} · Official Trailer',
        muxedStreamUri: cachedStream.muxed,
        previewVideoUri: cachedStream.preview,
        source: uri != null
            ? TrailerPlaybackSource.nativeStream
            : TrailerPlaybackSource.youtubeEmbed,
      );
    }

    final extracted = await _extractStreams(safeYtId);
    _streamCache[safeYtId] = (
      muxed: extracted.muxed,
      preview: extracted.preview,
      expiresAt: DateTime.now().add(_streamTtl),
    );

    return TrailerResolutionResult(
      youtubeId: safeYtId,
      title: resolvedTitle ?? '${item.title} · Official Trailer',
      muxedStreamUri: extracted.muxed,
      previewVideoUri: extracted.preview,
      source:
          extracted.muxed != null || (previewOnly && extracted.preview != null)
          ? TrailerPlaybackSource.nativeStream
          : TrailerPlaybackSource.youtubeEmbed,
    );
  }

  Future<({String? youtubeId, String? title})> _lookupYoutubeId(
    MediaItem item,
  ) async {
    try {
      if (item.type == MediaType.anime || item.id.startsWith('al-')) {
        final id = await _ref
            .read(anilistJikanServiceProvider)
            .fetchAnimeTrailerId(item)
            .timeout(const Duration(seconds: 6), onTimeout: () => null);
        if (id != null) {
          return (youtubeId: id, title: '${item.title} · Official PV');
        }
      } else {
        final creds = _ref.read(metadataCredentialsProvider);
        if (creds.hasTmdbKey) {
          final found = await _ref
              .read(tmdbMetadataServiceProvider)
              .fetchTrailerVideo(
                item: item,
                apiKey: creds.tmdbApiKey,
                proxyUrl: creds.tmdbProxyUrl,
                language: creds.metadataLanguage,
              )
              .timeout(const Duration(seconds: 6), onTimeout: () => null);
          if (found != null) {
            return (youtubeId: found.key, title: found.name);
          }
        }
      }

      // Final fallback: search YouTube directly for full widescreen official trailer.
      final results = await _client.search
          .search('${item.title} ${item.year} official trailer')
          .timeout(const Duration(seconds: 6));
      ({String youtubeId, String title})? fallbackPick;
      var bestScore = -9999;
      for (final video in results.take(8)) {
        if (video.isLive) continue;
        final safeId = PrisvaSecurityGuard.sanitizeYouTubeId(video.id.value);
        if (safeId == null) continue;

        final lower = video.title.toLowerCase();
        final seconds = video.duration?.inSeconds ?? 0;
        var score = 0;
        if (lower.contains('official') && lower.contains('trailer')) {
          score += 50;
        } else if (lower.contains('trailer') || lower.contains('pv')) {
          score += 25;
        }
        // Full trailers are typically 45s..270s; <42s is almost always a #Short / spot.
        if (seconds >= 45 && seconds <= 270) {
          score += 35;
        } else if (seconds > 0 && seconds < 42) {
          score -= 55;
        }
        if (lower.contains('#short') ||
            lower.contains('shorts') ||
            lower.contains('vertical') ||
            lower.contains('reaction') ||
            lower.contains('breakdown') ||
            lower.contains('explained') ||
            lower.contains('fan made')) {
          score -= 60;
        }

        final cleanTitle = PrisvaSecurityGuard.sanitizeText(
          video.title,
          maxLength: 80,
        );
        if (score > bestScore) {
          bestScore = score;
          fallbackPick = (youtubeId: safeId, title: cleanTitle);
        }
      }
      if (fallbackPick != null) {
        return (youtubeId: fallbackPick.youtubeId, title: fallbackPick.title);
      }
    } catch (e) {
      PrisvaLogger.error('Trailer', 'Trailer lookup error for ${item.id}', e);
    }
    return (youtubeId: null, title: null);
  }

  Future<({Uri? muxed, Uri? preview})> _extractStreams(String videoId) async {
    try {
      final manifest = await _client.videos.streamsClient
          .getManifest(
            videoId,
            ytClients: [YoutubeApiClient.ios, YoutubeApiClient.androidVr],
          )
          .timeout(const Duration(seconds: 10));
      final muxedInfo = manifest.muxed.isNotEmpty
          ? manifest.muxed.withHighestBitrate()
          : null;
      Uri? muxedUri;
      if (muxedInfo != null) {
        muxedUri = PrisvaSecurityGuard.validateMediaUri(
          muxedInfo.url.toString(),
        );
      }

      Uri? previewUri;
      final videoOnly = manifest.videoOnly
          .where((v) => v.videoQuality.index <= VideoQuality.high720.index)
          .toList();
      if (videoOnly.isNotEmpty) {
        videoOnly.sort((a, b) => b.bitrate.compareTo(a.bitrate));
        previewUri = PrisvaSecurityGuard.validateMediaUri(
          videoOnly.first.url.toString(),
        );
      } else if (manifest.hls.isNotEmpty) {
        final hlsSorted = manifest.hls.toList()
          ..sort((a, b) => b.bitrate.compareTo(a.bitrate));
        previewUri = PrisvaSecurityGuard.validateMediaUri(
          hlsSorted.first.url.toString(),
        );
        muxedUri ??= previewUri;
      }
      previewUri ??= muxedUri;
      return (muxed: muxedUri, preview: previewUri);
    } catch (e) {
      PrisvaLogger.log(
        'Trailer',
        'Direct stream extraction skipped for $videoId, falling back to embed: $e',
      );
      return (muxed: null, preview: null);
    }
  }
}

final trailerResolverProvider = Provider<TrailerResolverService>((ref) {
  final service = LiveTrailerResolverService(ref);
  ref.onDispose(service.dispose);
  return service;
});
