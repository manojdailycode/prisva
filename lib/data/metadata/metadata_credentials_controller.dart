import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/doh_resolver.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/anilist_jikan_service.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';

@immutable
class MetadataDiagnosticResult {
  const MetadataDiagnosticResult({
    required this.name,
    required this.ok,
    required this.detail,
    this.latencyMs,
  });

  final String name;
  final bool ok;
  final String detail;
  final int? latencyMs;
}

class MetadataCredentialsController extends Notifier<MetadataCredentialsState> {
  static const _vaultKeyTmdb = 'prisva_tmdb_api_credential';
  static const _prefProxyUrl = 'prisva_tmdb_proxy_url';
  static const _prefLanguage = 'prisva_metadata_language';
  static const _prefAdult = 'prisva_include_adult';

  bool _hydrated = false;

  @override
  MetadataCredentialsState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final initial = MetadataCredentialsState(
      tmdbProxyUrl: prefs.getString(_prefProxyUrl) ?? '',
      metadataLanguage: prefs.getString(_prefLanguage) ?? 'en-US',
      includeAdult: prefs.getBool(_prefAdult) ?? false,
    );
    if (!_hydrated) {
      _hydrated = true;
      Future.microtask(_loadVaultKey);
    }
    return initial;
  }

  Future<void> _loadVaultKey() async {
    try {
      final stored = await ref.read(secureVaultProvider).read(_vaultKeyTmdb);
      if (stored != null && stored.trim().isNotEmpty) {
        state = state.copyWith(tmdbApiKey: stored.trim());
      }
    } catch (e) {
      PrisvaLogger.error('Vault', 'Failed to read encrypted TMDB key', e);
    }
  }

  Future<bool> saveAndVerify({
    required String rawKey,
    String? rawProxyUrl,
  }) async {
    final key = rawKey.trim();
    final proxy = (rawProxyUrl ?? state.tmdbProxyUrl).trim();

    if (key.isNotEmpty && !PrisvaSecurityGuard.isValidTmdbCredential(key)) {
      state = state.copyWith(
        lastVerificationOk: false,
        statusMessage: 'Enter a valid 32-char TMDB v3 key or v4 Bearer token.',
      );
      return false;
    }

    if (proxy.isNotEmpty &&
        PrisvaSecurityGuard.validateExternalUrl(proxy) == null) {
      state = state.copyWith(
        lastVerificationOk: false,
        statusMessage:
            'Proxy URL must use public HTTPS (private/localhost IPs blocked).',
      );
      return false;
    }

    await ref.read(sharedPreferencesProvider).setString(_prefProxyUrl, proxy);

    if (key.isEmpty) {
      await clearKey();
      state = state.copyWith(tmdbProxyUrl: proxy);
      return true;
    }

    await ref.read(secureVaultProvider).write(_vaultKeyTmdb, key);
    state = state.copyWith(
      tmdbApiKey: key,
      tmdbProxyUrl: proxy,
      isVerifying: true,
      clearStatus: true,
    );

    try {
      final client = ref.read(resilientDioClientProvider);
      final base = buildTmdbApiBase(proxy);
      final isV4 = PrisvaSecurityGuard.isTmdbV4Token(key);
      final uri = base.replace(
        path:
            '${base.path.endsWith('/') ? base.path : '${base.path}/'}configuration',
        queryParameters: isV4 ? null : {'api_key': key},
      );
      final response = await client.getJson(
        uri,
        headers: isV4 ? {'Authorization': 'Bearer $key'} : null,
        maxRetries: 0,
      );

      final ok = response.statusCode == 200;
      state = state.copyWith(
        isVerifying: false,
        lastVerificationOk: ok,
        statusMessage: ok
            ? (proxy.isNotEmpty
                  ? 'Connected via HTTPS Proxy ✓'
                  : 'Connected to TMDB ✓')
            : 'TMDB rejected credential (HTTP ${response.statusCode})',
      );
      return ok;
    } on DioException catch (e) {
      final timeout =
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.connectionError;
      state = state.copyWith(
        isVerifying: false,
        lastVerificationOk: false,
        statusMessage: timeout
            ? 'Key saved encrypted. Direct TMDB timed out — configure an HTTPS Proxy URL below.'
            : 'Verification error: ${e.type.name}',
      );
      return false;
    }
  }

  Future<void> clearKey() async {
    await ref.read(secureVaultProvider).delete(_vaultKeyTmdb);
    state = state.copyWith(
      tmdbApiKey: '',
      lastVerificationOk: false,
      statusMessage: 'TMDB key removed from device vault.',
    );
    PrisvaLogger.log('Vault', 'Cleared TMDB credential from encrypted vault');
  }

  Future<void> setLanguage(String lang) async {
    state = state.copyWith(metadataLanguage: lang);
    await ref.read(sharedPreferencesProvider).setString(_prefLanguage, lang);
  }

  Future<void> setIncludeAdult(bool include) async {
    state = state.copyWith(includeAdult: include);
    await ref.read(sharedPreferencesProvider).setBool(_prefAdult, include);
  }

  static Uri buildTmdbApiBase(String proxyUrl) {
    final trimmed = proxyUrl.trim();
    if (trimmed.isNotEmpty) {
      final parsed = PrisvaSecurityGuard.validateExternalUrl(trimmed);
      if (parsed != null) {
        final normalizedPath =
            parsed.path.endsWith('/3') || parsed.path.endsWith('/3/')
            ? parsed.path
            : '${parsed.path.endsWith('/') ? parsed.path.substring(0, parsed.path.length - 1) : parsed.path}/3';
        return parsed.replace(path: normalizedPath);
      }
    }
    return Uri.parse('https://api.themoviedb.org/3');
  }

  static String buildTmdbImageUrl(
    String? path, {
    String size = 'w500',
    String proxyUrl = '',
  }) {
    if (path == null || path.trim().isEmpty) return '';
    final cleanPath = path.startsWith('/') ? path : '/$path';
    final trimmedProxy = proxyUrl.trim();
    if (trimmedProxy.isNotEmpty) {
      final parsed = PrisvaSecurityGuard.validateExternalUrl(trimmedProxy);
      if (parsed != null) {
        return parsed.replace(path: '/t/p/$size$cleanPath').toString();
      }
    }
    return 'https://image.tmdb.org/t/p/$size$cleanPath';
  }

  Future<List<MetadataDiagnosticResult>> runDiagnostics({
    String? tmdbKeyOverride,
    String? proxyUrlOverride,
  }) async {
    final tmdb = ref.read(tmdbMetadataServiceProvider);
    final anilist = ref.read(anilistJikanServiceProvider);
    final client = ref.read(resilientDioClientProvider);

    final overrideKey = tmdbKeyOverride?.trim() ?? '';
    final overrideProxy = proxyUrlOverride?.trim() ?? '';
    final tmdbKey = overrideKey.isNotEmpty ? overrideKey : state.tmdbApiKey;
    final proxy = overrideProxy.isNotEmpty ? overrideProxy : state.tmdbProxyUrl;

    Future<MetadataDiagnosticResult> testTmdb() async {
      if (!PrisvaSecurityGuard.isValidTmdbCredential(tmdbKey)) {
        return const MetadataDiagnosticResult(
          name: 'TMDB API (Movies & Series)',
          ok: false,
          detail: 'No valid TMDB key entered yet',
        );
      }
      final sw = Stopwatch()..start();
      final items = await tmdb
          .fetchTrendingAndUpcoming(
            apiKey: tmdbKey,
            proxyUrl: proxy,
            language: state.metadataLanguage,
            includeAdult: state.includeAdult,
          )
          .timeout(const Duration(seconds: 7), onTimeout: () => const []);
      sw.stop();
      if (items.isEmpty) {
        return MetadataDiagnosticResult(
          name: 'TMDB API (Movies & Series)',
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          detail: 'Failed or timed out — check key/proxy',
        );
      }
      final via = proxy.isNotEmpty
          ? 'Proxy'
          : (DohResolver.hasCachedResolution('api.themoviedb.org')
                ? 'DoH Bypass'
                : 'Direct TLS');
      return MetadataDiagnosticResult(
        name: 'TMDB API (Movies & Series)',
        ok: true,
        latencyMs: sw.elapsedMilliseconds,
        detail: '$via · ${items.length} items (e.g. ${items.first.title})',
      );
    }

    Future<MetadataDiagnosticResult> testAniList() async {
      final sw = Stopwatch()..start();
      final items = await anilist
          .fetchTrendingAnime(includeAdult: state.includeAdult, proxyUrl: proxy)
          .timeout(const Duration(seconds: 7), onTimeout: () => const []);
      sw.stop();
      if (items.isEmpty) {
        return MetadataDiagnosticResult(
          name: 'AniList GraphQL (No Key)',
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          detail: 'No response',
        );
      }
      return MetadataDiagnosticResult(
        name: 'AniList GraphQL (No Key)',
        ok: true,
        latencyMs: sw.elapsedMilliseconds,
        detail: '${items.length} live anime (e.g. ${items.first.title})',
      );
    }

    Future<MetadataDiagnosticResult> testKitsu() async {
      final sw = Stopwatch()..start();
      try {
        final res = await client
            .getJson(
              AniListJikanService.kitsuTrendingUri(limit: 1),
              headers: const {'Accept': 'application/vnd.api+json'},
              maxRetries: 0,
            )
            .timeout(const Duration(seconds: 6));
        sw.stop();
        final dataList =
            (res.data is Map<String, dynamic>
                ? (res.data as Map<String, dynamic>)['data'] as List?
                : null) ??
            const [];
        final ok = res.statusCode == 200 && dataList.isNotEmpty;
        return MetadataDiagnosticResult(
          name: 'Kitsu CDN Fallback (No Key)',
          ok: ok,
          latencyMs: sw.elapsedMilliseconds,
          detail: ok
              ? 'HTTP 200 · Cloudflare CDN Ready'
              : 'HTTP ${res.statusCode ?? 0} · Unavailable',
        );
      } catch (_) {
        sw.stop();
        return MetadataDiagnosticResult(
          name: 'Kitsu CDN Fallback (No Key)',
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          detail: 'Timed out',
        );
      }
    }

    Future<MetadataDiagnosticResult> testJikan() async {
      final sw = Stopwatch()..start();
      final viaProxy = proxy.isNotEmpty;
      try {
        final res = await client
            .getJson(
              AniListJikanService.jikanUri(
                '/v4/top/anime?filter=airing&limit=1',
                proxyUrl: proxy,
              ),
              headers: const {
                'User-Agent': 'Prisva/1.0 (https://github.com/prisva-app)',
              },
              maxRetries: 0,
            )
            .timeout(const Duration(seconds: 4));
        sw.stop();
        final ok = res.statusCode == 200;
        return MetadataDiagnosticResult(
          name: 'Jikan MAL (Tertiary)',
          ok: ok,
          latencyMs: sw.elapsedMilliseconds,
          detail: ok
              ? (viaProxy
                    ? 'Proxy HTTP 200 OK · Ready'
                    : 'HTTP 200 OK · Fallback Ready')
              : 'HTTP ${res.statusCode} · AniList & Kitsu Active',
        );
      } catch (_) {
        sw.stop();
        return MetadataDiagnosticResult(
          name: 'Jikan MAL (Tertiary)',
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          detail: viaProxy
              ? 'Proxy/Upstream Jikan timeout (AniList + Kitsu active)'
              : 'Hetzner origin timed out on ISP (AniList + Kitsu active)',
        );
      }
    }

    Future<MetadataDiagnosticResult> testImageCdn() async {
      final sw = Stopwatch()..start();
      try {
        final uri = Uri.parse(
          buildTmdbImageUrl(
            '/1E5baAaEse26fej7uHcjOgEE2t2.jpg',
            size: 'w185',
            proxyUrl: proxy,
          ),
        );
        final res = await client
            .probeBytes(uri)
            .timeout(const Duration(seconds: 6));
        sw.stop();
        final bytes = res.data?.length ?? 0;
        final ok = res.statusCode == 200 && bytes > 100;
        return MetadataDiagnosticResult(
          name: 'TMDB Image CDN (image.tmdb.org)',
          ok: ok,
          latencyMs: sw.elapsedMilliseconds,
          detail: ok
              ? 'HTTP 200 · ${(bytes / 1024).toStringAsFixed(1)} KB poster loaded'
              : 'HTTP ${res.statusCode ?? 0} failed',
        );
      } catch (_) {
        sw.stop();
        return MetadataDiagnosticResult(
          name: 'TMDB Image CDN (image.tmdb.org)',
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          detail: 'Blocked or timed out',
        );
      }
    }

    return Future.wait([
      testTmdb(),
      testImageCdn(),
      testAniList(),
      testKitsu(),
      testJikan(),
    ]);
  }
}

final metadataCredentialsProvider =
    NotifierProvider<MetadataCredentialsController, MetadataCredentialsState>(
      MetadataCredentialsController.new,
    );
