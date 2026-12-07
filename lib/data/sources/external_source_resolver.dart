import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

/// Query parameters for resolving playable streams for a movie/series/anime episode.
@immutable
class StreamResolutionQuery {
  const StreamResolutionQuery({
    required this.item,
    this.season = 1,
    this.episode = 1,
    this.isDub = false,
  });

  final MediaItem item;
  final int season;
  final int episode;
  final bool isDub;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is StreamResolutionQuery &&
        other.item.id == item.id &&
        other.item.tmdbId == item.tmdbId &&
        other.item.anilistId == item.anilistId &&
        other.season == season &&
        other.episode == episode &&
        other.isDub == isDub;
  }

  @override
  int get hashCode =>
      Object.hash(item.id, item.tmdbId, item.anilistId, season, episode, isDub);
}

/// Resolves user-configured external JSON backends, JS extensions, and M3U playlists
/// into normalized [StreamCandidate] objects with zero hardcoded media links.
class ExternalSourceResolver {
  ExternalSourceResolver(this._client);

  final ResilientDioClient _client;

  static Uri deriveJsonBaseUri(Uri manifestUri) {
    final segments = List<String>.from(manifestUri.pathSegments);
    if (segments.isNotEmpty && segments.last.toLowerCase().endsWith('.json')) {
      segments.removeLast();
    }
    return manifestUri.replace(
      pathSegments: segments,
      query: null,
      fragment: null,
    );
  }

  Future<SourcePingResult> pingSource(SourcePluginConfig source) async {
    final uri = PrisvaSecurityGuard.validateExternalUrl(
      source.url,
      allowLocalNetwork: source.allowLocalNetwork,
    );
    if (uri == null) {
      return const SourcePingResult(isOnline: false, latencyMs: 0);
    }

    final sw = Stopwatch()..start();
    try {
      switch (source.kind) {
        case SourceKind.json:
          final res = await _client.getJson(uri, maxRetries: 0);
          sw.stop();
          final ok = res.statusCode != null && res.statusCode! < 400;
          String? name;
          var types = const ['movie', 'series', 'anime'];
          if (res.data is Map<String, dynamic>) {
            final map = res.data as Map<String, dynamic>;
            final rawName = map['name']?.toString();
            if (rawName != null && rawName.trim().isNotEmpty) {
              name = PrisvaSecurityGuard.sanitizeText(rawName, maxLength: 60);
            }
            if (map['types'] is List) {
              types = (map['types'] as List)
                  .map((e) => e.toString().toLowerCase())
                  .toList();
            }
          }
          return SourcePingResult(
            isOnline: ok,
            latencyMs: sw.elapsedMilliseconds,
            discoveredName: name,
            supportedTypes: types,
          );

        case SourceKind.js:
        case SourceKind.m3u:
          final res = await _client.getText(uri, maxRetries: 0);
          sw.stop();
          final body = res.data ?? '';
          final ok =
              res.statusCode != null &&
              res.statusCode! < 400 &&
              body.trim().isNotEmpty;
          return SourcePingResult(
            isOnline: ok,
            latencyMs: sw.elapsedMilliseconds,
          );
      }
    } catch (e) {
      sw.stop();
      PrisvaLogger.log(
        'Sources',
        'Ping failed for ${source.name}: ${PrisvaSecurityGuard.redactSecrets(e.toString())}',
      );
      return const SourcePingResult(isOnline: false, latencyMs: 0);
    }
  }

  Future<List<StreamCandidate>> resolveStreams({
    required List<SourcePluginConfig> sources,
    required StreamResolutionQuery query,
  }) async {
    final enabled = sources.where((s) => s.isEnabled).toList();
    if (enabled.isEmpty) return const [];

    final futures = enabled.map(
      (source) => _resolveSingleSource(source, query).timeout(
        const Duration(seconds: 7),
        onTimeout: () => const <StreamCandidate>[],
      ),
    );
    final lists = await Future.wait(futures);
    return [for (final list in lists) ...list];
  }

  Future<List<StreamCandidate>> _resolveSingleSource(
    SourcePluginConfig source,
    StreamResolutionQuery query,
  ) async {
    final uri = PrisvaSecurityGuard.validateExternalUrl(
      source.url,
      allowLocalNetwork: source.allowLocalNetwork,
    );
    if (uri == null) return const [];

    final sw = Stopwatch()..start();
    try {
      switch (source.kind) {
        case SourceKind.json:
          return await _resolveJsonBackend(source, uri, query, sw);
        case SourceKind.m3u:
          return await _resolveM3uSource(source, uri, query, sw);
        case SourceKind.js:
          return await _resolveJsExtension(source, uri, query, sw);
      }
    } catch (e) {
      PrisvaLogger.log(
        'Sources',
        'Resolve failed (${source.name}): ${PrisvaSecurityGuard.redactSecrets(e.toString())}',
      );
      return const [];
    }
  }

  Future<List<StreamCandidate>> _resolveJsonBackend(
    SourcePluginConfig source,
    Uri manifestUri,
    StreamResolutionQuery query,
    Stopwatch sw,
  ) async {
    final base = deriveJsonBaseUri(manifestUri);
    final typeSeg = switch (query.item.type) {
      MediaType.anime => 'anime',
      MediaType.series => 'series',
      _ => 'movie',
    };
    final safeId = query.item.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final segments = [
      ...base.pathSegments.where((s) => s.isNotEmpty),
      'streams',
      typeSeg,
      '${safeId.isEmpty ? 'item' : safeId}.json',
    ];

    final qp = <String, String>{
      if (query.item.tmdbId != null) 'tmdbId': '${query.item.tmdbId}',
      if (query.item.anilistId != null) 'anilistId': '${query.item.anilistId}',
      if (query.item.type != MediaType.movie) 'season': '${query.season}',
      if (query.item.type != MediaType.movie) 'episode': '${query.episode}',
      if (query.item.type == MediaType.anime) 'dub': query.isDub ? '1' : '0',
      'title': query.item.title,
    };

    final targetUri = base.replace(pathSegments: segments, queryParameters: qp);
    try {
      final res = await _client.getJson(targetUri, maxRetries: 1);
      sw.stop();
      if (res.statusCode != null && res.statusCode! < 400) {
        final data = res.data is String
            ? jsonDecode(res.data as String)
            : res.data;
        final parsed = parseJsonStreamsResponse(
          data: data,
          source: source,
          latencyMs: sw.elapsedMilliseconds,
        );
        if (parsed.isNotEmpty) return parsed;
      }
    } catch (_) {
      // Fall through to root endpoint check below if sub-route is unavailable.
    }

    // Fallback: some single-endpoint JSON backends serve `{ "streams": [...] }` directly at source URL.
    if (manifestUri != targetUri) {
      try {
        final rootRes = await _client.getJson(manifestUri, maxRetries: 0);
        if (!sw.isRunning) sw.start();
        sw.stop();
        if (rootRes.statusCode != null && rootRes.statusCode! < 400) {
          final rootData = rootRes.data is String
              ? jsonDecode(rootRes.data as String)
              : rootRes.data;
          return parseJsonStreamsResponse(
            data: rootData,
            source: source,
            latencyMs: sw.elapsedMilliseconds,
          );
        }
      } catch (_) {}
    }
    return const [];
  }

  Future<List<StreamCandidate>> _resolveM3uSource(
    SourcePluginConfig source,
    Uri playlistUri,
    StreamResolutionQuery query,
    Stopwatch sw,
  ) async {
    final res = await _client.getText(playlistUri, maxRetries: 1);
    sw.stop();
    if (res.statusCode == null || res.statusCode! >= 400) return const [];
    return parseM3uPlaylist(
      rawText: res.data ?? '',
      source: source,
      queryTitle: query.item.title,
      latencyMs: sw.elapsedMilliseconds,
    );
  }

  Future<List<StreamCandidate>> _resolveJsExtension(
    SourcePluginConfig source,
    Uri scriptUri,
    StreamResolutionQuery query,
    Stopwatch sw,
  ) async {
    final res = await _client.getText(scriptUri, maxRetries: 1);
    sw.stop();
    if (res.statusCode == null || res.statusCode! >= 400) return const [];
    return evaluateDeclarativeJsExtension(
      scriptText: res.data ?? '',
      source: source,
      query: query,
      latencyMs: sw.elapsedMilliseconds,
    );
  }

  /// Parses `{ "streams": [...] }` or `[...]` JSON stream payloads.
  static List<StreamCandidate> parseJsonStreamsResponse({
    required dynamic data,
    required SourcePluginConfig source,
    required int latencyMs,
  }) {
    final rawList = data is Map<String, dynamic>
        ? (data['streams'] as List<dynamic>? ?? const <dynamic>[])
        : (data is List<dynamic> ? data : const <dynamic>[]);

    final results = <StreamCandidate>[];
    for (var i = 0; i < rawList.length; i++) {
      final entry = rawList[i];
      if (entry is! Map) continue;
      final rawUrl = entry['url']?.toString() ?? '';
      final safeUri = PrisvaSecurityGuard.validateMediaUri(
        rawUrl,
        allowHttpStream: true,
      );
      if (safeUri == null) continue;

      final label = PrisvaSecurityGuard.sanitizeText(
        entry['label']?.toString() ?? '${source.name} Stream ${i + 1}',
        maxLength: 80,
      );
      final quality = PrisvaSecurityGuard.sanitizeText(
        entry['quality']?.toString() ?? 'Auto',
        maxLength: 24,
      );
      final format = PrisvaSecurityGuard.sanitizeText(
        entry['format']?.toString() ?? _inferFormatFromUri(safeUri),
        maxLength: 16,
      ).toLowerCase();

      final safeHeaders = <String, String>{};
      if (entry['headers'] is Map) {
        for (final pair in (entry['headers'] as Map).entries) {
          final k = pair.key.toString().trim();
          final v = pair.value.toString().trim();
          if (k.isNotEmpty &&
              v.isNotEmpty &&
              k.toLowerCase() != 'cookie' &&
              k.toLowerCase() != 'set-cookie') {
            safeHeaders[k] = PrisvaSecurityGuard.sanitizeText(
              v,
              maxLength: 512,
            );
          }
        }
      }

      final subs = <SubtitleOption>[];
      if (entry['subtitles'] is List) {
        final rawSubs = entry['subtitles'] as List;
        for (var j = 0; j < rawSubs.length; j++) {
          final sub = rawSubs[j];
          if (sub is! Map) continue;
          final subUri = PrisvaSecurityGuard.validateMediaUri(
            sub['url']?.toString() ?? '',
            allowHttpStream: source.allowLocalNetwork,
          );
          if (subUri == null) continue;
          subs.add(
            SubtitleOption(
              id: 'sub-${source.id}-$i-$j',
              label: PrisvaSecurityGuard.sanitizeText(
                sub['label']?.toString() ?? sub['lang']?.toString() ?? 'Sub',
                maxLength: 40,
              ),
              languageCode: PrisvaSecurityGuard.sanitizeText(
                sub['lang']?.toString() ?? 'und',
                maxLength: 12,
              ),
              url: subUri.toString(),
            ),
          );
        }
      }

      results.add(
        StreamCandidate(
          id: entry['id']?.toString().trim().isNotEmpty == true
              ? entry['id'].toString().trim()
              : '${source.id}-$i',
          sourceName: source.name,
          label: label.isEmpty ? '${source.name} · Auto' : label,
          url: safeUri.toString(),
          quality: quality.isEmpty ? 'Auto' : quality,
          format: format.isEmpty ? 'm3u8' : format,
          latencyMs: latencyMs,
          headers: safeHeaders,
          subtitles: subs,
        ),
      );
    }
    return results;
  }

  /// Parses `#EXTM3U` / `#EXTINF` entries into [StreamCandidate]s, prioritizing
  /// entries whose title matches [queryTitle].
  static List<StreamCandidate> parseM3uPlaylist({
    required String rawText,
    required SourcePluginConfig source,
    required String queryTitle,
    required int latencyMs,
  }) {
    final lines = rawText.split(RegExp(r'\r?\n'));
    final allEntries = <_M3uEntry>[];
    String? pendingTitle;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#EXTINF')) {
        final commaIdx = line.lastIndexOf(',');
        if (commaIdx >= 0 && commaIdx < line.length - 1) {
          pendingTitle = PrisvaSecurityGuard.sanitizeText(
            line.substring(commaIdx + 1),
            maxLength: 80,
          );
        }
        continue;
      }
      if (line.startsWith('#')) continue;

      final safeUri = PrisvaSecurityGuard.validateMediaUri(
        line,
        allowHttpStream: true,
      );
      if (safeUri == null) {
        pendingTitle = null;
        continue;
      }

      allEntries.add(
        _M3uEntry(
          title: (pendingTitle != null && pendingTitle.isNotEmpty)
              ? pendingTitle
              : '${source.name} Stream ${allEntries.length + 1}',
          uri: safeUri,
        ),
      );
      pendingTitle = null;
    }

    if (allEntries.isEmpty) return const [];

    final tokens = queryTitle
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 3)
        .toList();

    final scored = allEntries.map((entry) {
      final lower = entry.title.toLowerCase();
      var score = 0;
      for (final tok in tokens) {
        if (lower.contains(tok)) score += 1;
      }
      return (entry: entry, score: score);
    }).toList()..sort((a, b) => b.score.compareTo(a.score));

    return scored.take(12).toList().asMap().entries.map((pair) {
      final idx = pair.key;
      final entry = pair.value.entry;
      return StreamCandidate(
        id: '${source.id}-m3u-$idx',
        sourceName: source.name,
        label: entry.title,
        url: entry.uri.toString(),
        quality: 'Playlist',
        format: _inferFormatFromUri(entry.uri),
        latencyMs: latencyMs,
      );
    }).toList();
  }

  /// Evaluates a user-provided declarative Prisva `.js` extension module safely in Dart
  /// (supports `manifest`, `baseUrl`, `extraQuery`, and standard movie/tv/anime routing).
  static List<StreamCandidate> evaluateDeclarativeJsExtension({
    required String scriptText,
    required SourcePluginConfig source,
    required StreamResolutionQuery query,
    required int latencyMs,
  }) {
    if (!scriptText.contains('getStreams')) return const [];

    final baseMatch = RegExp(
      r'''(?:const|let|var)\s+baseUrl\s*=\s*["']([^"']*)["']''',
    ).firstMatch(scriptText);
    final extraMatch = RegExp(
      r'''(?:const|let|var)\s+extraQuery\s*=\s*["']([^"']*)["']''',
    ).firstMatch(scriptText);

    final baseUrl = (baseMatch?.group(1) ?? '').trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final extraQuery = (extraMatch?.group(1) ?? '').trim();

    if (baseUrl.isNotEmpty) {
      String path = '';
      if (query.item.type == MediaType.anime && query.item.anilistId != null) {
        path = '/anilist/${query.item.anilistId}/${query.episode}';
      } else if (query.item.type == MediaType.series &&
          query.item.tmdbId != null) {
        path = '/tv/${query.item.tmdbId}/${query.season}/${query.episode}';
      } else if (query.item.tmdbId != null) {
        path = '/movie/${query.item.tmdbId}';
      }
      if (path.isNotEmpty) {
        var full = '$baseUrl$path';
        if (extraQuery.isNotEmpty) {
          full = '$full?$extraQuery';
        }
        if (query.item.type == MediaType.anime && query.isDub) {
          full = full.contains('?') ? '$full&dub=1' : '$full?dub=1';
        }
        final safeUri = PrisvaSecurityGuard.validateMediaUri(
          full,
          allowHttpStream: true,
        );
        if (safeUri != null) {
          return [
            StreamCandidate(
              id: '${source.id}-js-embed',
              sourceName: source.name,
              label: '${source.name} · JS Extension',
              url: safeUri.toString(),
              quality: 'Auto',
              format: 'embed',
              latencyMs: latencyMs,
            ),
          ];
        }
      }
    }

    // Fallback: extract explicit HTTPS stream URLs declared inside getStreams()
    final urlMatch = RegExp(
      r'''url\s*:\s*["'](https://[^"']+)["']''',
    ).firstMatch(scriptText);
    if (urlMatch != null) {
      final safeUri = PrisvaSecurityGuard.validateMediaUri(urlMatch.group(1)!);
      if (safeUri != null) {
        return [
          StreamCandidate(
            id: '${source.id}-js-direct',
            sourceName: source.name,
            label: '${source.name} · JS Stream',
            url: safeUri.toString(),
            quality: 'Auto',
            format: _inferFormatFromUri(safeUri),
            latencyMs: latencyMs,
          ),
        ];
      }
    }

    return const [];
  }

  static String _inferFormatFromUri(Uri uri) {
    final path = uri.path.toLowerCase();
    if (path.endsWith('.m3u8')) return 'm3u8';
    if (path.endsWith('.mp4')) return 'mp4';
    if (path.endsWith('.mkv')) return 'mkv';
    if (path.endsWith('.mpd')) return 'mpd';
    if (path.contains('/embed/')) return 'embed';
    return 'm3u8';
  }
}

class _M3uEntry {
  const _M3uEntry({required this.title, required this.uri});
  final String title;
  final Uri uri;
}

final externalSourceResolverProvider = Provider<ExternalSourceResolver>((ref) {
  return ExternalSourceResolver(ref.watch(resilientDioClientProvider));
});
