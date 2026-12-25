import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/firebase/prisva_firebase_service.dart';
import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/anilist_account_service.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/data/sources/external_source_resolver.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/search/search_controller.dart';

@immutable
class PlayerPreferencesState {
  const PlayerPreferencesState({
    this.hardwareDecoding = true,
    this.skipSeconds = 10,
    this.autoSkipIntro = true,
    this.defaultPlayMode = 'In-App Player',
    this.preferredAudio = 'Original / Japanese',
    this.preferredSubtitle = 'English',
    this.subtitleFontSize = 18.0,
    this.subtitleBgOpacity = 0.40,
    this.subtitleOutline = true,
  });

  final bool hardwareDecoding;
  final int skipSeconds;
  final bool autoSkipIntro;
  final String defaultPlayMode;
  final String preferredAudio;
  final String preferredSubtitle;
  final double subtitleFontSize;
  final double subtitleBgOpacity;
  final bool subtitleOutline;

  PlayerPreferencesState copyWith({
    bool? hardwareDecoding,
    int? skipSeconds,
    bool? autoSkipIntro,
    String? defaultPlayMode,
    String? preferredAudio,
    String? preferredSubtitle,
    double? subtitleFontSize,
    double? subtitleBgOpacity,
    bool? subtitleOutline,
  }) {
    return PlayerPreferencesState(
      hardwareDecoding: hardwareDecoding ?? this.hardwareDecoding,
      skipSeconds: skipSeconds ?? this.skipSeconds,
      autoSkipIntro: autoSkipIntro ?? this.autoSkipIntro,
      defaultPlayMode: defaultPlayMode ?? this.defaultPlayMode,
      preferredAudio: preferredAudio ?? this.preferredAudio,
      preferredSubtitle: preferredSubtitle ?? this.preferredSubtitle,
      subtitleFontSize: subtitleFontSize ?? this.subtitleFontSize,
      subtitleBgOpacity: subtitleBgOpacity ?? this.subtitleBgOpacity,
      subtitleOutline: subtitleOutline ?? this.subtitleOutline,
    );
  }
}

class PlayerPreferencesController extends Notifier<PlayerPreferencesState> {
  static const _hwKey = 'prisva_pref_hw_decode';
  static const _skipKey = 'prisva_pref_skip_sec';
  static const _autoSkipKey = 'prisva_pref_auto_skip';
  static const _fontKey = 'prisva_pref_sub_font';
  static const _opacityKey = 'prisva_pref_sub_opacity';
  static const _outlineKey = 'prisva_pref_sub_outline';

  @override
  PlayerPreferencesState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return PlayerPreferencesState(
      hardwareDecoding: prefs.getBool(_hwKey) ?? true,
      skipSeconds: prefs.getInt(_skipKey) ?? 10,
      autoSkipIntro: prefs.getBool(_autoSkipKey) ?? true,
      subtitleFontSize: prefs.getDouble(_fontKey) ?? 18.0,
      subtitleBgOpacity: prefs.getDouble(_opacityKey) ?? 0.40,
      subtitleOutline: prefs.getBool(_outlineKey) ?? true,
    );
  }

  Future<void> setHardwareDecoding(bool v) async {
    state = state.copyWith(hardwareDecoding: v);
    await ref.read(sharedPreferencesProvider).setBool(_hwKey, v);
  }

  Future<void> setSkipSeconds(int sec) async {
    state = state.copyWith(skipSeconds: sec);
    await ref.read(sharedPreferencesProvider).setInt(_skipKey, sec);
  }

  Future<void> setAutoSkipIntro(bool v) async {
    state = state.copyWith(autoSkipIntro: v);
    await ref.read(sharedPreferencesProvider).setBool(_autoSkipKey, v);
  }

  void setDefaultPlayMode(String mode) =>
      state = state.copyWith(defaultPlayMode: mode);
  void setPreferredAudio(String audio) =>
      state = state.copyWith(preferredAudio: audio);
  void setPreferredSubtitle(String sub) =>
      state = state.copyWith(preferredSubtitle: sub);

  Future<void> setSubtitleFontSize(double size) async {
    state = state.copyWith(subtitleFontSize: size);
    await ref.read(sharedPreferencesProvider).setDouble(_fontKey, size);
  }

  Future<void> setSubtitleBgOpacity(double opacity) async {
    state = state.copyWith(subtitleBgOpacity: opacity);
    await ref.read(sharedPreferencesProvider).setDouble(_opacityKey, opacity);
  }

  Future<void> setSubtitleOutline(bool v) async {
    state = state.copyWith(subtitleOutline: v);
    await ref.read(sharedPreferencesProvider).setBool(_outlineKey, v);
  }
}

final playerPreferencesProvider =
    NotifierProvider<PlayerPreferencesController, PlayerPreferencesState>(
      PlayerPreferencesController.new,
    );

class SourcesController extends Notifier<List<SourcePluginConfig>> {
  static const _storageKey = 'prisva_user_sources_v1';
  static const _authVaultPrefix = 'prisva_source_auth_';
  static const int maxSavedSources = 50;
  static const int recommendedMaxEnabledSources = 15;

  @override
  List<SourcePluginConfig> build() {
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    if (useDemoSeed) {
      return ref.watch(mockCatalogRepositoryProvider).fetchInitialSources();
    }
    final raw = ref.watch(sharedPreferencesProvider).getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final out = <SourcePluginConfig>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final m = Map<String, dynamic>.from(item);
          final id = (m['id'] ?? '').toString();
          final url = (m['url'] ?? '').toString();
          if (id.isEmpty || url.isEmpty) continue;
          final rawLatency = m['latencyMs'];
          final latencyMs = rawLatency is num
              ? rawLatency.toInt()
              : (rawLatency is String ? int.tryParse(rawLatency) ?? 0 : 0);
          final rawUpdated = m['updatedAtMs'];
          final updatedAtMs = rawUpdated is num
              ? rawUpdated.toInt()
              : (rawUpdated is String ? int.tryParse(rawUpdated) ?? 0 : 0);
          final rawCatalog = m['discoveredCatalog'];
          final discoveredCatalog = rawCatalog is Map
              ? SourceManifestCatalog.fromJson(
                  Map<String, dynamic>.from(rawCatalog),
                )
              : null;
          List<String> strList(dynamic rawVal, List<String> fallback) {
            if (rawVal is List) {
              return rawVal.map((e) => e.toString()).toList();
            }
            return fallback;
          }

          out.add(
            SourcePluginConfig(
              id: id,
              name: (m['name'] ?? '').toString(),
              url: url,
              kind: SourceKind.values.firstWhere(
                (k) => k.name == m['kind']?.toString(),
                orElse: () => SourceKind.json,
              ),
              isEnabled: m['isEnabled'] is bool ? m['isEnabled'] as bool : true,
              isOnline: m['isOnline'] is bool ? m['isOnline'] as bool : true,
              latencyMs: latencyMs,
              types: strList(m['types'], const ['movie', 'series', 'anime']),
              enabledTypes: strList(m['enabledTypes'], const [
                'movie',
                'series',
                'anime',
              ]),
              enableStreaming: m['enableStreaming'] is bool
                  ? m['enableStreaming'] as bool
                  : true,
              enableDirectDownload: m['enableDirectDownload'] is bool
                  ? m['enableDirectDownload'] as bool
                  : true,
              enableTorrents: m['enableTorrents'] is bool
                  ? m['enableTorrents'] as bool
                  : true,
              disabledSubSources: strList(m['disabledSubSources'], const []),
              disabledProviders: strList(m['disabledProviders'], const []),
              discoveredCatalog: discoveredCatalog,
              allowLocalNetwork: m['allowLocalNetwork'] is bool
                  ? m['allowLocalNetwork'] as bool
                  : false,
              updatedAtMs: updatedAtMs,
            ),
          );
        } catch (_) {
          // Skip tampered source entry safely.
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  void _persist(List<SourcePluginConfig> list) {
    if (ref.read(useDemoCatalogSeedProvider)) return;
    ref
        .read(sharedPreferencesProvider)
        .setString(
          _storageKey,
          jsonEncode(
            list
                .map(
                  (s) => {
                    'id': s.id,
                    'name': s.name,
                    'url': s.url,
                    'kind': s.kind.name,
                    'isEnabled': s.isEnabled,
                    'isOnline': s.isOnline,
                    'latencyMs': s.latencyMs,
                    'types': s.types,
                    'enabledTypes': s.enabledTypes,
                    'enableStreaming': s.enableStreaming,
                    'enableDirectDownload': s.enableDirectDownload,
                    'enableTorrents': s.enableTorrents,
                    'disabledSubSources': s.disabledSubSources,
                    'disabledProviders': s.disabledProviders,
                    if (s.discoveredCatalog != null)
                      'discoveredCatalog': s.discoveredCatalog!.toJson(),
                    'allowLocalNetwork': s.allowLocalNetwork,
                    'updatedAtMs': s.updatedAtMs,
                  },
                )
                .toList(),
          ),
        );
  }

  void toggleSource(String id, bool enabled) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state
        .map(
          (s) => s.id == id
              ? s.copyWith(isEnabled: enabled, updatedAtMs: nowMs)
              : s,
        )
        .toList();
    state = next;
    _persist(next);
    final updated = next.where((s) => s.id == id).firstOrNull;
    if (updated != null && _shouldCloudSyncSources()) {
      unawaited(ref.read(firebaseSyncServiceProvider).upsertSource(updated));
    }
  }

  void removeSource(String id) {
    final next = state.where((s) => s.id != id).toList();
    state = next;
    _persist(next);
    unawaited(ref.read(secureVaultProvider).delete('$_authVaultPrefix$id'));
    if (_shouldCloudSyncSources()) {
      unawaited(ref.read(firebaseSyncServiceProvider).deleteSource(id));
    }
    PrisvaLogger.log('Sources', 'Deleted source $id');
  }

  void applyCloudSources(List<SourcePluginConfig> cloudSources) {
    state = cloudSources;
    _persist(cloudSources);
  }

  Future<void> clearAllUserSources() async {
    final prevIds = state.map((s) => s.id).toList();
    state = const [];
    if (!ref.read(useDemoCatalogSeedProvider)) {
      await ref.read(sharedPreferencesProvider).remove(_storageKey);
    }
    final vault = ref.read(secureVaultProvider);
    for (final id in prevIds) {
      unawaited(vault.delete('$_authVaultPrefix$id'));
    }
  }

  Future<void> setSourceAuthToken(String sourceId, String token) async {
    final clean = token.trim();
    final key = '$_authVaultPrefix$sourceId';
    if (clean.isEmpty) {
      await ref.read(secureVaultProvider).delete(key);
    } else {
      await ref.read(secureVaultProvider).write(key, clean);
    }
    await retrySource(sourceId);
  }

  Future<bool> hasSourceAuthToken(String sourceId) async {
    try {
      final token = await ref
          .read(secureVaultProvider)
          .read('$_authVaultPrefix$sourceId');
      return token != null && token.trim().isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  void mergeBackupSources(List<SourcePluginConfig> restored) {
    if (restored.isEmpty) return;
    final existingUrls = state.map((s) => s.url).toSet();
    final added = restored
        .where(
          (s) =>
              !existingUrls.contains(s.url) && !state.any((x) => x.id == s.id),
        )
        .toList();
    if (added.isEmpty) return;
    final next = [...state, ...added];
    state = next;
    _persist(next);
    if (_shouldCloudSyncSources()) {
      final fb = ref.read(firebaseSyncServiceProvider);
      for (final s in added) {
        unawaited(fb.upsertSource(s));
      }
    }
  }

  bool _shouldCloudSyncSources() {
    if (ref.read(useDemoCatalogSeedProvider)) return false;
    final firebase = ref.read(firebaseSyncServiceProvider);
    final prefs = ref.read(sharedPreferencesProvider);
    return firebase.isReady &&
        firebase.currentUser != null &&
        (prefs.getBool('prisva_sync_sources') ?? true);
  }

  void reorder(int oldIndex, int newIndex) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final list = List<SourcePluginConfig>.from(state);
    final moved = list.removeAt(oldIndex).copyWith(updatedAtMs: nowMs);
    list.insert(newIndex.clamp(0, list.length), moved);
    state = list;
    _persist(list);
  }

  Duration? cooldownRemaining(String sourceId) {
    return ref.read(externalSourceResolverProvider).cooldownRemaining(sourceId);
  }

  static List<String> _seedDefaultDisabledProviders(
    SourceManifestCatalog? catalog,
  ) {
    if (catalog == null) return const [];
    final disabled = <String>{};
    for (final indexer in catalog.torrent) {
      for (final list in indexer.providersByType.values) {
        for (final p in list) {
          if (!p.defaultEnabled) disabled.add(p.id.toLowerCase());
        }
      }
    }
    return disabled.toList();
  }

  void _updateSource(
    String id,
    SourcePluginConfig Function(SourcePluginConfig) transform,
  ) {
    final next = state.map((s) => s.id == id ? transform(s) : s).toList();
    state = next;
    _persist(next);
    final updated = next.where((s) => s.id == id).firstOrNull;
    if (updated != null && _shouldCloudSyncSources()) {
      unawaited(ref.read(firebaseSyncServiceProvider).upsertSource(updated));
    }
  }

  void toggleSourceCategory(String sourceId, String mediaType, bool enabled) {
    final key = mediaType.toLowerCase();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _updateSource(sourceId, (s) {
      final nextTypes = Set<String>.from(s.enabledTypes);
      if (enabled) {
        nextTypes.add(key);
      } else {
        nextTypes.remove(key);
      }
      return s.copyWith(enabledTypes: nextTypes.toList(), updatedAtMs: nowMs);
    });
  }

  void toggleSourcePurpose(
    String sourceId, {
    bool? streaming,
    bool? directDownload,
    bool? torrents,
  }) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _updateSource(
      sourceId,
      (s) => s.copyWith(
        enableStreaming: streaming ?? s.enableStreaming,
        enableDirectDownload: directDownload ?? s.enableDirectDownload,
        enableTorrents: torrents ?? s.enableTorrents,
        updatedAtMs: nowMs,
      ),
    );
  }

  void toggleSubSource(String sourceId, String subSourceId, bool enabled) {
    final key = subSourceId.toLowerCase();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _updateSource(sourceId, (s) {
      final disabled = Set<String>.from(s.disabledSubSources);
      if (enabled) {
        disabled.remove(key);
      } else {
        disabled.add(key);
      }
      return s.copyWith(
        disabledSubSources: disabled.toList(),
        updatedAtMs: nowMs,
      );
    });
  }

  void toggleProvider(String sourceId, String providerId, bool enabled) {
    final key = providerId.toLowerCase();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _updateSource(sourceId, (s) {
      final disabled = Set<String>.from(s.disabledProviders);
      if (enabled) {
        disabled.remove(key);
      } else {
        disabled.add(key);
      }
      return s.copyWith(
        disabledProviders: disabled.toList(),
        updatedAtMs: nowMs,
      );
    });
  }

  void setProvidersForCategory(
    String sourceId,
    String mediaType, {
    required bool enableAll,
    bool resetToDefaults = false,
  }) {
    final key = mediaType.toLowerCase();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _updateSource(sourceId, (s) {
      final catalog = s.discoveredCatalog;
      if (catalog == null) return s;
      final disabled = Set<String>.from(s.disabledProviders);
      for (final indexer in catalog.torrent) {
        final list = indexer.providersByType[key] ?? const [];
        for (final p in list) {
          final pid = p.id.toLowerCase();
          if (resetToDefaults) {
            if (p.defaultEnabled) {
              disabled.remove(pid);
            } else {
              disabled.add(pid);
            }
          } else if (enableAll) {
            disabled.remove(pid);
          } else {
            disabled.add(pid);
          }
        }
      }
      return s.copyWith(
        disabledProviders: disabled.toList(),
        updatedAtMs: nowMs,
      );
    });
  }

  SourcePluginConfig _applyManifestSync(
    SourcePluginConfig src,
    SourcePingResult ping, {
    required bool isNewSource,
    String? overrideName,
  }) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!ping.isOnline && !isNewSource) {
      return src.copyWith(
        name: overrideName ?? ping.discoveredName ?? src.name,
        isOnline: false,
        latencyMs: ping.latencyMs,
        updatedAtMs: nowMs,
      );
    }

    final oldTypes = src.types.map((e) => e.toLowerCase()).toSet();
    final nextTypes = ping.supportedTypes;
    final List<String> nextEnabledTypes;
    if (isNewSource) {
      nextEnabledTypes = nextTypes;
    } else if (nextTypes.isEmpty) {
      nextEnabledTypes = src.enabledTypes;
    } else {
      final enabledSet = src.enabledTypes.map((e) => e.toLowerCase()).toSet();
      nextEnabledTypes = [
        for (final t in nextTypes)
          if (enabledSet.contains(t.toLowerCase()) ||
              !oldTypes.contains(t.toLowerCase()))
            t,
      ];
    }

    final newCatalog = ping.discoveredCatalog;
    final oldCatalog = src.discoveredCatalog;
    var nextEnableStreaming = src.enableStreaming;
    var nextEnableDirectDownload = src.enableDirectDownload;
    var nextEnableTorrents = src.enableTorrents;

    if (newCatalog != null && !newCatalog.isEmpty) {
      final hasStreaming = newCatalog.streaming.isNotEmpty;
      final hasDirectDownload = newCatalog.directDownload.isNotEmpty;
      final hasTorrents = newCatalog.torrent.isNotEmpty;

      if (isNewSource || oldCatalog == null || oldCatalog.isEmpty) {
        nextEnableStreaming = isNewSource
            ? hasStreaming
            : (hasStreaming ? src.enableStreaming : false);
        nextEnableDirectDownload = isNewSource
            ? hasDirectDownload
            : (hasDirectDownload ? src.enableDirectDownload : false);
        nextEnableTorrents = isNewSource
            ? hasTorrents
            : (hasTorrents ? src.enableTorrents : false);
      } else {
        nextEnableStreaming = !hasStreaming
            ? false
            : (!oldCatalog.streaming.isNotEmpty ? true : src.enableStreaming);
        nextEnableDirectDownload = !hasDirectDownload
            ? false
            : (!oldCatalog.directDownload.isNotEmpty
                  ? true
                  : src.enableDirectDownload);
        nextEnableTorrents = !hasTorrents
            ? false
            : (!oldCatalog.torrent.isNotEmpty ? true : src.enableTorrents);
      }
    }

    return src.copyWith(
      name: overrideName ?? ping.discoveredName ?? src.name,
      isOnline: ping.isOnline,
      latencyMs: ping.latencyMs,
      types: nextTypes,
      enabledTypes: nextEnabledTypes,
      discoveredCatalog: newCatalog ?? oldCatalog,
      enableStreaming: nextEnableStreaming,
      enableDirectDownload: nextEnableDirectDownload,
      enableTorrents: nextEnableTorrents,
      disabledProviders: isNewSource
          ? _seedDefaultDisabledProviders(newCatalog)
          : src.disabledProviders,
      updatedAtMs: nowMs,
    );
  }

  Future<void> retrySource(String sourceId) async {
    final resolver = ref.read(externalSourceResolverProvider);
    resolver.resetCooldown(sourceId);
    final idx = state.indexWhere((s) => s.id == sourceId);
    if (idx < 0) return;
    final src = state[idx];
    final ping = await resolver.pingSource(src);
    final updated = List<SourcePluginConfig>.from(state);
    updated[idx] = _applyManifestSync(src, ping, isNewSource: false);
    state = updated;
    _persist(updated);
  }

  Future<String?> addValidatedSource({
    required String name,
    required String rawUrl,
    required SourceKind kind,
    bool allowLocalNetwork = false,
    String? authToken,
  }) async {
    if (state.length >= maxSavedSources) {
      return 'Source limit ($maxSavedSources) reached. Remove an unused source first.';
    }
    final safeUri = PrisvaSecurityGuard.validateExternalUrl(
      rawUrl,
      allowLocalNetwork: allowLocalNetwork,
    );
    if (safeUri == null) {
      return 'Blocked: Use a valid HTTPS URL (or toggle Allow Local LAN for 192.168.x.x servers).';
    }
    final cleanName = PrisvaSecurityGuard.sanitizeText(name, maxLength: 60);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final draftId = 'src-$nowMs';
    final cleanToken = (authToken ?? '').trim();
    if (cleanToken.isNotEmpty) {
      await ref
          .read(secureVaultProvider)
          .write('$_authVaultPrefix$draftId', cleanToken);
    }

    final probeDraft = SourcePluginConfig(
      id: draftId,
      name: cleanName.isNotEmpty ? cleanName : safeUri.host,
      url: safeUri.toString(),
      kind: kind,
      allowLocalNetwork: allowLocalNetwork,
      updatedAtMs: nowMs,
    );

    final resolver = ref.read(externalSourceResolverProvider);
    final ping = await resolver.pingSource(probeDraft);
    if (ping.requiresAuth) {
      await ref.read(secureVaultProvider).delete('$_authVaultPrefix$draftId');
      return 'Authentication required (HTTP ${ping.statusCode}). Enter a valid Bearer Token / Gateway Secret.';
    }
    final resolvedName = cleanName.isNotEmpty
        ? cleanName
        : (ping.discoveredName ?? safeUri.host);
    if (resolvedName.isEmpty) {
      await ref.read(secureVaultProvider).delete('$_authVaultPrefix$draftId');
      return 'Enter a valid source name.';
    }

    final addedSource = _applyManifestSync(
      probeDraft,
      ping,
      isNewSource: true,
      overrideName: resolvedName,
    );
    final next = [addedSource, ...state];
    state = next;
    _persist(next);
    if (_shouldCloudSyncSources()) {
      unawaited(
        ref.read(firebaseSyncServiceProvider).upsertSource(addedSource),
      );
    }
    PrisvaLogger.log('Sources', 'Added ${kind.name} source: $resolvedName');
    return null;
  }

  Future<void> pingAllSources() async {
    final resolver = ref.read(externalSourceResolverProvider);
    resolver.resetAllCooldowns();
    final snapshot = state;
    final updated = List<SourcePluginConfig?>.filled(snapshot.length, null);
    const poolSize = 4;
    for (var start = 0; start < snapshot.length; start += poolSize) {
      final end = (start + poolSize < snapshot.length)
          ? start + poolSize
          : snapshot.length;
      await Future.wait([
        for (var i = start; i < end; i++)
          resolver.pingSource(snapshot[i]).then((ping) {
            updated[i] = _applyManifestSync(
              snapshot[i],
              ping,
              isNewSource: false,
            );
          }),
      ]);
    }
    final next = updated.whereType<SourcePluginConfig>().toList();
    state = next;
    _persist(next);
  }
}

final sourcesControllerProvider =
    NotifierProvider<SourcesController, List<SourcePluginConfig>>(
      SourcesController.new,
    );

class AccountSessionController extends Notifier<UserAccountSession> {
  static const _signedInKey = 'prisva_account_signed_in';
  static const _nameKey = 'prisva_account_name';
  static const _emailKey = 'prisva_account_email';
  static const _syncWatchlistKey = 'prisva_sync_watchlist';
  static const _syncHistoryKey = 'prisva_sync_history';
  static const _syncSourcesKey = 'prisva_sync_sources';
  bool _didInitialSync = false;
  Future<void>? _inFlightSync;

  @override
  UserAccountSession build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final firebase = ref.watch(firebaseSyncServiceProvider);
    final fbUser = firebase.isReady ? firebase.currentUser : null;

    final signedIn = fbUser != null || (prefs.getBool(_signedInKey) ?? false);
    final resolvedName = (fbUser?.displayName ?? '').trim().isNotEmpty
        ? fbUser!.displayName!.trim()
        : (prefs.getString(_nameKey) ??
              (fbUser?.email?.split('@').first ?? 'Guest Cinema'));
    final resolvedEmail = (fbUser?.email ?? '').trim().isNotEmpty
        ? fbUser!.email!.trim()
        : (prefs.getString(_emailKey) ?? '');

    final session = UserAccountSession(
      isSignedIn: signedIn,
      displayName: signedIn ? resolvedName : 'Guest Cinema',
      email: signedIn ? resolvedEmail : '',
      anilistHandle: null,
      lastSyncedLabel: signedIn
          ? (fbUser != null ? 'Cloud Active' : 'Synced · Just now')
          : 'Local Only',
      syncWatchlist: prefs.getBool(_syncWatchlistKey) ?? true,
      syncHistory: prefs.getBool(_syncHistoryKey) ?? true,
      syncSources: prefs.getBool(_syncSourcesKey) ?? true,
    );

    if (fbUser != null && !_didInitialSync) {
      _didInitialSync = true;
      Future<void>.microtask(syncNow);
    }
    return session;
  }

  Future<PrisvaAuthOutcome> signInWithGoogle() async {
    final firebase = ref.read(firebaseSyncServiceProvider);
    final outcome = await firebase.signInWithGoogle();
    if (!outcome.success) return outcome;
    await signIn(name: outcome.displayName, email: outcome.email);
    await syncNow();
    return outcome;
  }

  Future<PrisvaAuthOutcome> signInOrRegisterWithEmail({
    required String email,
    required String password,
    required bool createAccount,
    String? displayName,
  }) async {
    final firebase = ref.read(firebaseSyncServiceProvider);
    final outcome = await firebase.signInOrRegisterWithEmail(
      email: email,
      password: password,
      createAccount: createAccount,
      displayName: displayName,
    );
    if (!outcome.success) return outcome;
    await signIn(name: outcome.displayName, email: outcome.email);
    await syncNow();
    return outcome;
  }

  Future<String?> sendPasswordReset(String email) {
    return ref.read(firebaseSyncServiceProvider).sendPasswordReset(email);
  }

  Future<void> signIn({required String name, required String email}) async {
    final safeName = PrisvaSecurityGuard.sanitizeText(name, maxLength: 60);
    final safeEmail = PrisvaSecurityGuard.sanitizeText(email, maxLength: 80);
    final resolvedName = safeName.isEmpty ? 'Prisva Member' : safeName;
    final resolvedEmail = safeEmail.isEmpty ? 'member@prisva.app' : safeEmail;

    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_signedInKey, true);
    await prefs.setString(_nameKey, resolvedName);
    await prefs.setString(_emailKey, resolvedEmail);

    state = state.copyWith(
      isSignedIn: true,
      displayName: resolvedName,
      email: resolvedEmail,
      lastSyncedLabel: 'Synced · Just now',
    );
    await ref
        .read(notificationsControllerProvider.notifier)
        .setCloudAlertsSignedIn(true);
    PrisvaLogger.log('Auth', 'Signed in to Prisva Cloud session');
  }

  Future<void> signOut() async {
    await ref.read(firebaseSyncServiceProvider).signOut();
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_signedInKey, false);
    await prefs.remove(_nameKey);
    await prefs.remove(_emailKey);
    _didInitialSync = false;
    state = const UserAccountSession(isSignedIn: false);
    await ref
        .read(notificationsControllerProvider.notifier)
        .clearAllUserAlerts();
    await ref.read(libraryControllerProvider.notifier).clearAllLocalUserData();
    await ref.read(sourcesControllerProvider.notifier).clearAllUserSources();
    await ref
        .read(universalSearchControllerProvider.notifier)
        .clearRecentsAndReset();
    await ref.read(anilistAccountControllerProvider.notifier).disconnect();
    ref.read(cloudSyncPendingRetryProvider.notifier).state = false;
    PrisvaLogger.log('Auth', 'Signed out to Guest Local Mode');
  }

  Future<String?> deleteCloudAccount() async {
    final error = await ref.read(firebaseSyncServiceProvider).deleteAccount();
    if (error != null) return error;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_signedInKey, false);
    await prefs.remove(_nameKey);
    await prefs.remove(_emailKey);
    _didInitialSync = false;
    state = const UserAccountSession(isSignedIn: false);
    await ref
        .read(notificationsControllerProvider.notifier)
        .clearAllUserAlerts();
    await ref.read(libraryControllerProvider.notifier).clearAllLocalUserData();
    await ref.read(sourcesControllerProvider.notifier).clearAllUserSources();
    await ref
        .read(universalSearchControllerProvider.notifier)
        .clearRecentsAndReset();
    await ref.read(anilistAccountControllerProvider.notifier).disconnect();
    ref.read(cloudSyncPendingRetryProvider.notifier).state = false;
    PrisvaLogger.log('Auth', 'Deleted Firebase cloud account');
    return null;
  }

  void markSyncRetryNeeded() {
    if (!state.isSignedIn) return;
    ref.read(cloudSyncPendingRetryProvider.notifier).state = true;
    if (state.lastSyncedLabel != 'Sync Retry Needed') {
      state = state.copyWith(lastSyncedLabel: 'Sync Retry Needed');
    }
  }

  Future<void> syncNow() {
    final existing = _inFlightSync;
    if (existing != null) return existing;
    final run = _performSyncNow().whenComplete(() {
      _inFlightSync = null;
    });
    _inFlightSync = run;
    return run;
  }

  Future<void> _performSyncNow() async {
    if (!state.isSignedIn) return;
    final firebase = ref.read(firebaseSyncServiceProvider);
    if (!firebase.isReady || firebase.currentUser == null) {
      state = state.copyWith(lastSyncedLabel: 'Synced · Just now');
      return;
    }

    state = state.copyWith(lastSyncedLabel: 'Syncing…');
    try {
      final libState = ref.read(libraryControllerProvider);
      final sources = ref.read(sourcesControllerProvider);
      final alerts = ref.read(notificationsControllerProvider).items;

      final snapshot = await firebase.syncAll(
        session: state,
        localLibrary: libState.entries,
        localHistory: libState.history,
        localSources: sources,
        localAlerts: alerts,
        localTombstonesMs: ref
            .read(libraryControllerProvider.notifier)
            .deletedTombstonesMs,
      );
      if (snapshot == null) {
        state = state.copyWith(lastSyncedLabel: 'Sync Paused');
        return;
      }

      if (snapshot.syncWatchlist == true || snapshot.syncHistory == true) {
        ref
            .read(libraryControllerProvider.notifier)
            .applyCloudSnapshot(
              library: snapshot.syncWatchlist == true ? snapshot.library : null,
              history: snapshot.syncHistory == true ? snapshot.history : null,
            );
      }
      if (snapshot.syncSources == true) {
        ref
            .read(sourcesControllerProvider.notifier)
            .applyCloudSources(snapshot.sources);
      }
      ref
          .read(notificationsControllerProvider.notifier)
          .applyCloudAlerts(snapshot.alerts);

      if (ref.read(anilistAccountControllerProvider).isConnected) {
        await ref
            .read(anilistAccountControllerProvider.notifier)
            .syncAnimeList();
      }

      final prefs = ref.read(sharedPreferencesProvider);
      if (snapshot.syncWatchlist != null) {
        await prefs.setBool(_syncWatchlistKey, snapshot.syncWatchlist!);
      }
      if (snapshot.syncHistory != null) {
        await prefs.setBool(_syncHistoryKey, snapshot.syncHistory!);
      }
      if (snapshot.syncSources != null) {
        await prefs.setBool(_syncSourcesKey, snapshot.syncSources!);
      }

      state = state.copyWith(
        displayName: (snapshot.displayName ?? '').trim().isNotEmpty
            ? snapshot.displayName!.trim()
            : state.displayName,
        email: (snapshot.email ?? '').trim().isNotEmpty
            ? snapshot.email!.trim()
            : state.email,
        syncWatchlist: snapshot.syncWatchlist ?? state.syncWatchlist,
        syncHistory: snapshot.syncHistory ?? state.syncHistory,
        syncSources: snapshot.syncSources ?? state.syncSources,
        lastSyncedLabel: 'Synced · Just now',
      );
      ref.read(cloudSyncPendingRetryProvider.notifier).state = false;
    } catch (e) {
      PrisvaLogger.error('Auth', 'Cloud sync error', e);
      ref.read(cloudSyncPendingRetryProvider.notifier).state = true;
      state = state.copyWith(lastSyncedLabel: 'Sync Retry Needed');
    }
  }

  Future<void> setSyncToggles({
    bool? watchlist,
    bool? history,
    bool? sources,
  }) async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (watchlist != null) {
      await prefs.setBool(_syncWatchlistKey, watchlist);
    }
    if (history != null) {
      await prefs.setBool(_syncHistoryKey, history);
    }
    if (sources != null) {
      await prefs.setBool(_syncSourcesKey, sources);
    }
    state = state.copyWith(
      syncWatchlist: watchlist,
      syncHistory: history,
      syncSources: sources,
    );
    final firebase = ref.read(firebaseSyncServiceProvider);
    if (firebase.isReady && firebase.currentUser != null) {
      unawaited(firebase.upsertUserProfile(state));
    }
  }
}

final accountSessionProvider =
    NotifierProvider<AccountSessionController, UserAccountSession>(
      AccountSessionController.new,
    );
