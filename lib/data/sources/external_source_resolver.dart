import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

part 'external_source_parsers.dart';

enum StreamPurposeFilter { all, streamOnly, downloadsAndTorrents }

/// Query parameters for resolving playable streams for a movie/series/anime episode.
@immutable
class StreamResolutionQuery {
  const StreamResolutionQuery({
    required this.item,
    this.season = 1,
    this.episode = 1,
    this.isDub = false,
    this.purposeFilter = StreamPurposeFilter.all,
  });

  final MediaItem item;
  final int season;
  final int episode;
  final bool isDub;
  final StreamPurposeFilter purposeFilter;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is StreamResolutionQuery &&
        other.item.id == item.id &&
        other.item.tmdbId == item.tmdbId &&
        other.item.imdbId == item.imdbId &&
        other.item.anilistId == item.anilistId &&
        other.season == season &&
        other.episode == episode &&
        other.isDub == isDub &&
        other.purposeFilter == purposeFilter;
  }

  @override
  int get hashCode => Object.hash(
    item.id,
    item.tmdbId,
    item.imdbId,
    item.anilistId,
    season,
    episode,
    isDub,
    purposeFilter,
  );
}

/// Layer 4/5 Source Resolution Repository bridging user-added external backends
/// (`/manifest.json`, `/streams/...`, Stremio addons, `/extension.js`, `/playlist.m3u8`)
/// with Layer 2 controllers (`SourcesController`) and Layer 1 players/downloaders.
///
/// Security & Resilience Contract:
///  - All external endpoints are validated via [PrisvaSecurityGuard.validateExternalUrl].
///  - Optional Bearer tokens (`GATEWAY_SECRET`) are read from encrypted [SecureVault]
///    (`prisva_source_auth_<id>`) and attached only on the exact origin hop.
///  - Fan-out executes in bounded pools (`maxConcurrentRequests = 4`) with Wave 1 latency
///    budget (`2.5s`) and a per-source circuit breaker (`3` errors -> `10m` cooldown).
class ExternalSourceResolver {
  ExternalSourceResolver(this._client, {this.authTokenReader});

  static const int maxConcurrentRequests = 4;
  static const int circuitFailureThreshold = 3;
  static const Duration circuitCooldownDuration = Duration(minutes: 10);
  static const Duration waveOneBudget = Duration(milliseconds: 2500);
  static const Duration perSourceTimeout = Duration(seconds: 6);

  final ResilientDioClient _client;
  final Future<String?> Function(String sourceId)? authTokenReader;
  final Map<String, _SourceCircuitState> _circuits = {};
  final Map<String, _StremioManifestMeta> _stremioManifests = {};

  Future<Map<String, String>?> _authHeadersFor(String sourceId) async {
    final reader = authTokenReader;
    if (reader == null) return null;
    try {
      final token = (await reader(sourceId))?.trim() ?? '';
      if (token.isEmpty) return null;
      return {'Authorization': 'Bearer $token'};
    } catch (_) {
      return null;
    }
  }

  Duration? cooldownRemaining(String sourceId, {DateTime? now}) {
    final entry = _circuits[sourceId];
    if (entry == null || entry.cooldownUntil == null) return null;
    final current = now ?? DateTime.now();
    final diff = entry.cooldownUntil!.difference(current);
    if (diff <= Duration.zero) {
      _circuits.remove(sourceId);
      return null;
    }
    return diff;
  }

  void resetCooldown(String sourceId) {
    _circuits.remove(sourceId);
  }

  void resetAllCooldowns() {
    _circuits.clear();
  }

  void _recordOutcome(String sourceId, {required bool succeeded}) {
    if (succeeded) {
      _circuits.remove(sourceId);
      return;
    }
    final prev = _circuits[sourceId] ?? const _SourceCircuitState();
    final nextFailures = prev.consecutiveFailures + 1;
    final until = nextFailures >= circuitFailureThreshold
        ? DateTime.now().add(circuitCooldownDuration)
        : prev.cooldownUntil;
    _circuits[sourceId] = _SourceCircuitState(
      consecutiveFailures: nextFailures,
      cooldownUntil: until,
    );
  }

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
    final authHeaders = await _authHeadersFor(source.id);
    try {
      switch (source.kind) {
        case SourceKind.json:
          final res = await _client.getJson(
            uri,
            headers: authHeaders,
            maxRetries: 0,
            allowLocalNetwork: source.allowLocalNetwork,
          );
          sw.stop();
          final ok = res.statusCode != null && res.statusCode! < 400;
          String? name;
          var types = const ['movie', 'series', 'anime'];
          SourceManifestCatalog? catalog;
          if (ok && res.data is Map<String, dynamic>) {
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
            if (map['sources'] is Map) {
              catalog = SourceManifestCatalog.fromJson(
                Map<String, dynamic>.from(map['sources'] as Map),
              );
            }
            final stremioMeta = _tryParseStremioManifest(map);
            if (stremioMeta != null) {
              _stremioManifests[source.id] = stremioMeta;
              if (stremioMeta.types.isNotEmpty) {
                types = stremioMeta.types;
              }
            }
          }
          return SourcePingResult(
            isOnline: ok,
            latencyMs: sw.elapsedMilliseconds,
            statusCode: res.statusCode,
            discoveredName: name,
            supportedTypes: types,
            discoveredCatalog: catalog,
          );

        case SourceKind.js:
        case SourceKind.m3u:
          final res = await _client.getText(
            uri,
            headers: authHeaders,
            maxRetries: 0,
            allowLocalNetwork: source.allowLocalNetwork,
          );
          sw.stop();
          final body = res.data ?? '';
          final ok =
              res.statusCode != null &&
              res.statusCode! < 400 &&
              body.trim().isNotEmpty;
          return SourcePingResult(
            isOnline: ok,
            latencyMs: sw.elapsedMilliseconds,
            statusCode: res.statusCode,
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
    SourcePriorityMode priorityMode = SourcePriorityMode.autoBestQuality,
  }) async {
    var latest = const <StreamCandidate>[];
    await for (final batch in resolveStreamsProgressively(
      sources: sources,
      query: query,
      priorityMode: priorityMode,
    )) {
      latest = batch;
    }
    return latest;
  }

  /// Resolves enabled healthy sources in bounded waves (`poolSize = 4`),
  /// yielding ranked [StreamCandidate] lists progressively so Wave 1 launches
  /// playback immediately while remaining mirrors stream into `PS2`.
  Stream<List<StreamCandidate>> resolveStreamsProgressively({
    required List<SourcePluginConfig> sources,
    required StreamResolutionQuery query,
    SourcePriorityMode priorityMode = SourcePriorityMode.autoBestQuality,
  }) async* {
    final enabled = <_IndexedSource>[];
    for (var i = 0; i < sources.length; i++) {
      final s = sources[i];
      if (!s.isEnabled) continue;
      if (cooldownRemaining(s.id) != null) continue;
      enabled.add(_IndexedSource(source: s, index: i));
    }
    if (enabled.isEmpty) {
      yield const <StreamCandidate>[];
      return;
    }

    final cumulative = <StreamCandidate>[];
    final seenUrls = <String>{};

    void mergeBatch(List<StreamCandidate> candidates) {
      for (final c in candidates) {
        final key = '${c.sourceName}|${c.url}';
        if (seenUrls.add(key)) {
          cumulative.add(c);
        }
      }
    }

    // Wave 1: Top priority batch capped tightly so playback isn't stalled.
    final wave1Count = enabled.length < maxConcurrentRequests
        ? enabled.length
        : maxConcurrentRequests;
    final wave1 = enabled.sublist(0, wave1Count);
    final wave2Plus = enabled.sublist(wave1Count);

    final wave1Results = await Future.wait(
      wave1.map(
        (entry) => _resolveIndexedSource(
          entry.source,
          entry.index,
          query,
          timeout: wave2Plus.isEmpty ? perSourceTimeout : waveOneBudget,
        ),
      ),
    );
    for (final list in wave1Results) {
      mergeBatch(list);
    }
    yield rankStreams(cumulative, mode: priorityMode, preferDub: query.isDub);

    if (wave2Plus.isEmpty) return;

    // Wave 2+: Bounded pool batches (4 concurrent requests at a time).
    for (
      var offset = 0;
      offset < wave2Plus.length;
      offset += maxConcurrentRequests
    ) {
      final end = (offset + maxConcurrentRequests) > wave2Plus.length
          ? wave2Plus.length
          : offset + maxConcurrentRequests;
      final slice = wave2Plus.sublist(offset, end);
      final batchResults = await Future.wait(
        slice.map(
          (entry) => _resolveIndexedSource(
            entry.source,
            entry.index,
            query,
            timeout: perSourceTimeout,
          ),
        ),
      );
      var changed = false;
      for (final list in batchResults) {
        if (list.isNotEmpty) changed = true;
        mergeBatch(list);
      }
      if (changed) {
        yield rankStreams(
          cumulative,
          mode: priorityMode,
          preferDub: query.isDub,
        );
      }
    }
  }

  Future<List<StreamCandidate>> _resolveIndexedSource(
    SourcePluginConfig source,
    int sourceIndex,
    StreamResolutionQuery query, {
    required Duration timeout,
  }) async {
    try {
      final rawList = await _resolveSingleSource(
        source,
        query,
      ).timeout(timeout);
      _recordOutcome(source.id, succeeded: true);
      return rawList.map((c) => c.copyWith(sourceIndex: sourceIndex)).toList();
    } on TimeoutException {
      _recordOutcome(source.id, succeeded: false);
      PrisvaLogger.log('Sources', 'Timeout resolving ${source.name}');
      return const [];
    } catch (e) {
      _recordOutcome(source.id, succeeded: false);
      PrisvaLogger.log(
        'Sources',
        'Resolve failed (${source.name}): ${PrisvaSecurityGuard.redactSecrets(e.toString())}',
      );
      return const [];
    }
  }

  /// Scores and ranks streams using either [SourcePriorityMode.autoBestQuality]
  /// or [SourcePriorityMode.strictUserOrder], always placing secondary
  /// `magnet:` links after directly playable streams.
  static List<StreamCandidate> rankStreams(
    List<StreamCandidate> input, {
    SourcePriorityMode mode = SourcePriorityMode.autoBestQuality,
    bool preferDub = false,
  }) {
    final scored = input.map((c) {
      final s = _scoreStream(c, mode: mode, preferDub: preferDub);
      return c.copyWith(priorityScore: s);
    }).toList();
    scored.sort((a, b) => b.priorityScore.compareTo(a.priorityScore));
    return scored;
  }

  static int _scoreStream(
    StreamCandidate c, {
    required SourcePriorityMode mode,
    required bool preferDub,
  }) {
    if (c.isMagnet) {
      return -1000 - (c.sourceIndex * 10);
    }

    final fmt = c.format.toLowerCase();
    final formatBonus = switch (fmt) {
      'mkv' || 'mp4' => 400,
      'm3u8' => 300,
      'mpd' => 250,
      'embed' => 50,
      _ => 150,
    };

    final q = '${c.quality} ${c.label}'.toLowerCase();
    final resolutionBonus = q.contains('2160') || q.contains('4k')
        ? 200
        : (q.contains('1080') ? 150 : (q.contains('720') ? 100 : 50));

    final healthBonus = c.isOnline ? 40 : 0;
    final dubBonus =
        (preferDub && q.contains('dub')) || (!preferDub && q.contains('sub'))
        ? 25
        : 0;

    if (mode == SourcePriorityMode.strictUserOrder) {
      return (10000 - (c.sourceIndex * 1000)) +
          formatBonus +
          resolutionBonus +
          dubBonus -
          (c.latencyMs ~/ 50);
    }

    return formatBonus +
        resolutionBonus +
        healthBonus +
        dubBonus -
        (c.latencyMs ~/ 25) -
        (c.sourceIndex * 10);
  }

  Set<String> _allowedPurposes(
    SourcePluginConfig source,
    StreamPurposeFilter filter,
  ) {
    final sourceAllowed = <String>{
      if (source.enableStreaming) 'stream',
      if (source.enableDirectDownload) 'download',
      if (source.enableTorrents) 'torrent',
    };
    final queryAllowed = switch (filter) {
      StreamPurposeFilter.streamOnly => const {'stream', 'download'},
      StreamPurposeFilter.downloadsAndTorrents => const {'download', 'torrent'},
      StreamPurposeFilter.all => const {'stream', 'download', 'torrent'},
    };
    return sourceAllowed.intersection(queryAllowed);
  }

  List<StreamCandidate> _filterCandidatesBySourcePolicy(
    List<StreamCandidate> list,
    SourcePluginConfig source,
    StreamResolutionQuery query,
  ) {
    final allowed = _allowedPurposes(source, query.purposeFilter);
    final disabledProv = source.disabledProviders
        .map((e) => e.toLowerCase())
        .toSet();
    return list.where((c) {
      if (c.isMagnet) {
        if (!allowed.contains('torrent')) return false;
        final prov = c.providerName?.toLowerCase() ?? '';
        if (prov.isNotEmpty && disabledProv.contains(prov)) return false;
        return true;
      }
      if (c.isDownloadable) {
        return allowed.contains('download') || allowed.contains('stream');
      }
      return allowed.contains('stream');
    }).toList();
  }

  Future<List<StreamCandidate>> _resolveSingleSource(
    SourcePluginConfig source,
    StreamResolutionQuery query,
  ) async {
    final typeSeg = switch (query.item.type) {
      MediaType.anime => 'anime',
      MediaType.series => 'series',
      _ => 'movie',
    };
    if (!source.supportsTypeEnabled(typeSeg)) {
      return const [];
    }
    final allowedPurposes = _allowedPurposes(source, query.purposeFilter);
    if (allowedPurposes.isEmpty) {
      return const [];
    }

    final uri = PrisvaSecurityGuard.validateExternalUrl(
      source.url,
      allowLocalNetwork: source.allowLocalNetwork,
    );
    if (uri == null) {
      throw StateError('Blocked unsafe source URL');
    }

    final sw = Stopwatch()..start();
    final List<StreamCandidate> raw;
    switch (source.kind) {
      case SourceKind.json:
        raw = await _resolveJsonBackend(source, uri, query, sw);
      case SourceKind.m3u:
        raw = await _resolveM3uSource(source, uri, query, sw);
      case SourceKind.js:
        raw = await _resolveJsExtension(source, uri, query, sw);
    }
    return _filterCandidatesBySourcePolicy(raw, source, query);
  }

  Future<List<StreamCandidate>> _resolveJsonBackend(
    SourcePluginConfig source,
    Uri manifestUri,
    StreamResolutionQuery query,
    Stopwatch sw,
  ) async {
    final base = deriveJsonBaseUri(manifestUri);
    final cachedStremio = _stremioManifests[source.id];
    if (cachedStremio != null) {
      return _resolveStremioStreams(
        source: source,
        base: base,
        meta: cachedStremio,
        query: query,
        sw: sw,
      );
    }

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

    final allowedPurposes = _allowedPurposes(source, query.purposeFilter);
    final qp = <String, String>{
      if (query.item.tmdbId != null) 'tmdbId': '${query.item.tmdbId}',
      if (query.item.imdbId != null && query.item.imdbId!.isNotEmpty)
        'imdbId': query.item.imdbId!,
      if (query.item.anilistId != null) 'anilistId': '${query.item.anilistId}',
      if (query.item.type != MediaType.movie) 'season': '${query.season}',
      if (query.item.type != MediaType.movie) 'episode': '${query.episode}',
      if (query.item.type == MediaType.anime) 'dub': query.isDub ? '1' : '0',
      if (allowedPurposes.length < 3) 'purpose': allowedPurposes.join(','),
      if (source.disabledSubSources.isNotEmpty)
        'disabledSources': source.disabledSubSources.join(','),
      if (source.disabledProviders.isNotEmpty)
        'disabledProviders': source.disabledProviders.join(','),
      'title': query.item.title,
    };

    final targetUri = base.replace(pathSegments: segments, queryParameters: qp);
    final authHeaders = await _authHeadersFor(source.id);
    Object? lastError;
    int? lastBadStatus;
    var anyReachable = false;

    try {
      final res = await _client.getJson(
        targetUri,
        headers: authHeaders,
        maxRetries: 1,
        allowLocalNetwork: source.allowLocalNetwork,
      );
      sw.stop();
      if (res.statusCode != null && res.statusCode! < 400) {
        anyReachable = true;
        final data = res.data is String
            ? jsonDecode(res.data as String)
            : res.data;
        final parsed = parseJsonStreamsResponse(
          data: data,
          source: source,
          latencyMs: sw.elapsedMilliseconds,
        );
        if (parsed.isNotEmpty) return parsed;
      } else {
        lastBadStatus = res.statusCode;
      }
    } catch (e) {
      lastError = e;
      // Fall through to root endpoint check below if sub-route is unavailable.
    }

    // Fallback: single-endpoint JSON backends (`{ "streams": [...] }`) or Stremio `/manifest.json`.
    if (manifestUri != targetUri &&
        lastBadStatus != 401 &&
        lastBadStatus != 403) {
      try {
        final rootRes = await _client.getJson(
          manifestUri,
          headers: authHeaders,
          maxRetries: 0,
          allowLocalNetwork: source.allowLocalNetwork,
        );
        if (!sw.isRunning) sw.start();
        sw.stop();
        if (rootRes.statusCode != null && rootRes.statusCode! < 400) {
          anyReachable = true;
          final rootData = rootRes.data is String
              ? jsonDecode(rootRes.data as String)
              : rootRes.data;
          final stremioMeta = _tryParseStremioManifest(rootData);
          if (stremioMeta != null) {
            _stremioManifests[source.id] = stremioMeta;
            return await _resolveStremioStreams(
              source: source,
              base: base,
              meta: stremioMeta,
              query: query,
              sw: sw,
            );
          }
          return parseJsonStreamsResponse(
            data: rootData,
            source: source,
            latencyMs: sw.elapsedMilliseconds,
          );
        } else {
          lastBadStatus = rootRes.statusCode ?? lastBadStatus;
        }
      } catch (e) {
        lastError ??= e;
      }
    }
    if (!anyReachable &&
        (lastError != null ||
            lastBadStatus == 401 ||
            lastBadStatus == 403 ||
            (lastBadStatus ?? 0) >= 500)) {
      if (lastError != null) throw lastError;
      throw StateError('HTTP $lastBadStatus');
    }
    return const [];
  }

  Future<List<StreamCandidate>> _resolveStremioStreams({
    required SourcePluginConfig source,
    required Uri base,
    required _StremioManifestMeta meta,
    required StreamResolutionQuery query,
    required Stopwatch sw,
  }) async {
    final streamUri = _buildStremioStreamUri(
      base: base,
      meta: meta,
      query: query,
    );
    if (streamUri == null) return const [];
    if (!sw.isRunning) sw.start();
    final authHeaders = await _authHeadersFor(source.id);
    final res = await _client.getJson(
      streamUri,
      headers: authHeaders,
      maxRetries: 1,
      allowLocalNetwork: source.allowLocalNetwork,
    );
    sw.stop();
    if (res.statusCode == null || res.statusCode! >= 400) {
      if (res.statusCode == 401 ||
          res.statusCode == 403 ||
          (res.statusCode != null && res.statusCode! >= 500)) {
        throw StateError('HTTP ${res.statusCode}');
      }
      return const [];
    }
    final data = res.data is String ? jsonDecode(res.data as String) : res.data;
    return parseJsonStreamsResponse(
      data: data,
      source: source,
      latencyMs: sw.elapsedMilliseconds,
    );
  }

  /// Builds a Stremio addon `/stream/{type}/{id}.json` endpoint when a matching ID exists.
  static Uri? _buildStremioStreamUri({
    required Uri base,
    required _StremioManifestMeta meta,
    required StreamResolutionQuery query,
  }) {
    final imdb = query.item.imdbId?.trim() ?? '';
    final prefixes = meta.idPrefixes;
    String? rawId;
    if (imdb.isNotEmpty &&
        (prefixes.isEmpty || prefixes.any((p) => p == 'tt' || p == 'imdb:'))) {
      rawId = imdb;
    } else if (query.item.tmdbId != null && prefixes.contains('tmdb:')) {
      rawId = 'tmdb:${query.item.tmdbId}';
    } else if (query.item.anilistId != null && prefixes.contains('kitsu:')) {
      rawId = 'kitsu:${query.item.anilistId}';
    } else if (imdb.isNotEmpty) {
      rawId = imdb;
    }
    if (rawId == null || rawId.isEmpty) return null;

    final String stremioType;
    final String idSegment;
    final hasDeclaredTypes = meta.types.isNotEmpty;
    if (query.item.type == MediaType.anime) {
      if (hasDeclaredTypes &&
          !meta.types.contains('anime') &&
          !meta.types.contains('series')) {
        return null;
      }
      stremioType = meta.types.contains('anime') ? 'anime' : 'series';
      idSegment = rawId.startsWith('kitsu:')
          ? '$rawId:${query.episode}'
          : '$rawId:${query.season}:${query.episode}';
    } else if (query.item.type == MediaType.series) {
      if (hasDeclaredTypes && !meta.types.contains('series')) {
        return null;
      }
      stremioType = 'series';
      idSegment = '$rawId:${query.season}:${query.episode}';
    } else {
      if (hasDeclaredTypes && !meta.types.contains('movie')) {
        return null;
      }
      stremioType = 'movie';
      idSegment = rawId;
    }

    return base.replace(
      pathSegments: [
        ...base.pathSegments.where((s) => s.isNotEmpty),
        'stream',
        stremioType,
        '$idSegment.json',
      ],
      query: null,
      fragment: null,
    );
  }

  static _StremioManifestMeta? _tryParseStremioManifest(dynamic data) {
    if (data is! Map) return null;
    if (data['streams'] is List) return null;
    final resources = data['resources'];
    var hasStreamResource = false;
    if (resources is List) {
      for (final r in resources) {
        if (r is String && r.toLowerCase() == 'stream') {
          hasStreamResource = true;
          break;
        }
        if (r is Map && r['name']?.toString().toLowerCase() == 'stream') {
          hasStreamResource = true;
          break;
        }
      }
    }
    final hasAddonSignals =
        hasStreamResource ||
        (data['id'] is String &&
            (data['idPrefixes'] is List || data['catalogs'] is List));
    if (!hasAddonSignals) return null;

    final types = (data['types'] is List)
        ? (data['types'] as List)
              .map((e) => e.toString().toLowerCase().trim())
              .where((s) => s.isNotEmpty)
              .toList()
        : const <String>[];
    final idPrefixes = (data['idPrefixes'] is List)
        ? (data['idPrefixes'] as List)
              .map((e) => e.toString().trim())
              .where((s) => s.isNotEmpty)
              .toList()
        : const <String>[];
    return _StremioManifestMeta(types: types, idPrefixes: idPrefixes);
  }

  Future<List<StreamCandidate>> _resolveM3uSource(
    SourcePluginConfig source,
    Uri playlistUri,
    StreamResolutionQuery query,
    Stopwatch sw,
  ) async {
    final authHeaders = await _authHeadersFor(source.id);
    final res = await _client.getText(
      playlistUri,
      headers: authHeaders,
      maxRetries: 1,
      allowLocalNetwork: source.allowLocalNetwork,
    );
    sw.stop();
    if (res.statusCode == null || res.statusCode! >= 400) {
      throw StateError('HTTP ${res.statusCode ?? 'unknown'}');
    }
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
    final authHeaders = await _authHeadersFor(source.id);
    final res = await _client.getText(
      scriptUri,
      headers: authHeaders,
      maxRetries: 1,
      allowLocalNetwork: source.allowLocalNetwork,
    );
    sw.stop();
    if (res.statusCode == null || res.statusCode! >= 400) {
      throw StateError('HTTP ${res.statusCode ?? 'unknown'}');
    }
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
  }) => _parseJsonStreamsPayload(
    data: data,
    source: source,
    latencyMs: latencyMs,
  );

  /// Parses `#EXTM3U` / `#EXTINF` entries into [StreamCandidate]s, prioritizing
  /// entries whose title matches [queryTitle].
  static List<StreamCandidate> parseM3uPlaylist({
    required String rawText,
    required SourcePluginConfig source,
    required String queryTitle,
    required int latencyMs,
  }) => _parseM3uPlaylistText(
    rawText: rawText,
    source: source,
    queryTitle: queryTitle,
    latencyMs: latencyMs,
  );

  /// Evaluates a user-provided declarative Prisva `.js` extension module safely in Dart
  /// (supports `manifest`, `baseUrl`, `extraQuery`, and standard movie/tv/anime routing).
  static List<StreamCandidate> evaluateDeclarativeJsExtension({
    required String scriptText,
    required SourcePluginConfig source,
    required StreamResolutionQuery query,
    required int latencyMs,
  }) => _evaluateDeclarativeJsScript(
    scriptText: scriptText,
    source: source,
    query: query,
    latencyMs: latencyMs,
  );
}

class _StremioManifestMeta {
  const _StremioManifestMeta({required this.types, required this.idPrefixes});
  final List<String> types;
  final List<String> idPrefixes;
}

class _M3uEntry {
  const _M3uEntry({required this.title, required this.uri});
  final String title;
  final Uri uri;
}

class _IndexedSource {
  const _IndexedSource({required this.source, required this.index});
  final SourcePluginConfig source;
  final int index;
}

class _SourceCircuitState {
  const _SourceCircuitState({this.consecutiveFailures = 0, this.cooldownUntil});

  final int consecutiveFailures;
  final DateTime? cooldownUntil;
}

final externalSourceResolverProvider = Provider<ExternalSourceResolver>((ref) {
  final vault = ref.watch(secureVaultProvider);
  return ExternalSourceResolver(
    ref.watch(resilientDioClientProvider),
    authTokenReader: (sourceId) => vault.read('prisva_source_auth_$sourceId'),
  );
});
