import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/data/metadata/anilist_jikan_service.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/data/sources/external_source_resolver.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

/// Controls whether mock demo items seed empty catalogs (enabled only in legacy tests).
final useDemoCatalogSeedProvider = Provider<bool>((ref) => false);

/// Unified fast catalog provider with live TMDB + AniList/Jikan hydration
/// and clean demo-free runtime behavior.
class LiveCatalogNotifier extends AsyncNotifier<List<MediaItem>> {
  @override
  Future<List<MediaItem>> build() async {
    final mockRepo = ref.read(mockCatalogRepositoryProvider);
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    final mockItems = useDemoSeed
        ? mockRepo.fetchCatalog()
        : const <MediaItem>[];

    final creds = ref.watch(metadataCredentialsProvider);
    final tmdb = ref.read(tmdbMetadataServiceProvider);
    final anilist = ref.read(anilistJikanServiceProvider);

    try {
      final liveTmdbFuture = creds.hasTmdbKey
          ? tmdb.fetchTrendingAndUpcoming(
              apiKey: creds.tmdbApiKey,
              proxyUrl: creds.tmdbProxyUrl,
              language: creds.metadataLanguage,
              includeAdult: creds.includeAdult,
            )
          : Future.value(const <MediaItem>[]);

      final liveAnimeFuture = anilist.fetchTrendingAnime(
        includeAdult: creds.includeAdult,
        proxyUrl: creds.tmdbProxyUrl,
      );

      final results = await Future.wait([
        liveTmdbFuture.timeout(
          const Duration(seconds: 7),
          onTimeout: () => const <MediaItem>[],
        ),
        liveAnimeFuture.timeout(
          const Duration(seconds: 7),
          onTimeout: () => const <MediaItem>[],
        ),
      ]);

      final liveTmdb = results[0];
      final liveAnime = results[1];
      if (liveTmdb.isEmpty && liveAnime.isEmpty) {
        return mockItems;
      }

      // Live APIs succeeded -> NEVER mix image-less mock demo titles into real feeds.
      final seenIds = <String>{};
      final combined = <MediaItem>[];
      for (final item in [...liveTmdb, ...liveAnime]) {
        if (seenIds.add(item.id)) {
          combined.add(item);
        }
      }
      return combined;
    } catch (e) {
      PrisvaLogger.error('LiveCatalog', 'Live catalog fetch error', e);
      return mockItems;
    }
  }

  Future<void> refreshCatalog() async {
    final previousItems = state.valueOrNull;
    state = const AsyncLoading<List<MediaItem>>().copyWithPrevious(state);
    try {
      final refreshedItems = await build();
      if (previousItems != null &&
          previousItems.isNotEmpty &&
          refreshedItems.isEmpty) {
        final error = StateError('Catalog refresh returned no titles');
        PrisvaLogger.error(
          'LiveCatalog',
          'Refresh returned no titles; retaining previously loaded titles',
          error,
        );
        state = AsyncError<List<MediaItem>>(
          error,
          StackTrace.current,
        ).copyWithPrevious(AsyncData<List<MediaItem>>(previousItems));
        return;
      }
      state = AsyncData(refreshedItems);
    } catch (error, stackTrace) {
      PrisvaLogger.error(
        'LiveCatalog',
        'Catalog refresh failed',
        error,
        stackTrace,
      );
      if (previousItems != null && previousItems.isNotEmpty) {
        state = AsyncError<List<MediaItem>>(
          error,
          stackTrace,
        ).copyWithPrevious(AsyncData<List<MediaItem>>(previousItems));
      } else {
        state = AsyncError<List<MediaItem>>(error, stackTrace);
      }
    }
  }
}

final liveCatalogProvider =
    AsyncNotifierProvider<LiveCatalogNotifier, List<MediaItem>>(
      LiveCatalogNotifier.new,
    );

/// Resolves complete details (Episodes, Cast, Watch Order, Chapters, Streams) by mediaId.
final mediaDetailProvider = FutureProvider.family<MediaDetailBundle, String>((
  ref,
  mediaId,
) async {
  final mockRepo = ref.read(mockCatalogRepositoryProvider);
  final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
  final catalog =
      ref.watch(liveCatalogProvider).valueOrNull ?? const <MediaItem>[];
  final libraryMatch = ref
      .read(libraryControllerProvider)
      .entries
      .cast<LibraryEntry?>()
      .firstWhere((e) => e?.mediaId == mediaId, orElse: () => null)
      ?.item;
  final baseItem =
      catalog.cast<MediaItem?>().firstWhere(
        (i) => i?.id == mediaId,
        orElse: () => null,
      ) ??
      libraryMatch ??
      (useDemoSeed
          ? mockRepo.fetchCatalog().cast<MediaItem?>().firstWhere(
              (i) => i?.id == mediaId,
              orElse: () => null,
            )
          : null) ??
      _stubFromMediaId(mediaId, useDemoSeed ? mockRepo : null);

  final creds = ref.watch(metadataCredentialsProvider);
  final userSources = ref.watch(sourcesControllerProvider);
  final enabledSources = userSources.where((s) => s.isEnabled).toList();
  MediaDetailBundle? liveBundle;

  if (baseItem.id.startsWith('al-')) {
    liveBundle = await ref
        .read(anilistJikanServiceProvider)
        .fetchAnimeDetail(baseItem);
  } else if (baseItem.id.startsWith('kitsu-')) {
    liveBundle = await ref
        .read(anilistJikanServiceProvider)
        .fetchKitsuDetail(baseItem);
  } else if (baseItem.tmdbId != null && creds.hasTmdbKey) {
    liveBundle = await ref
        .read(tmdbMetadataServiceProvider)
        .fetchMediaDetail(
          baseItem: baseItem,
          apiKey: creds.tmdbApiKey,
          proxyUrl: creds.tmdbProxyUrl,
          language: creds.metadataLanguage,
        );
  }

  final priorityMode = ref.watch(
    featureFlagsProvider.select((f) => f.sourcePriorityMode),
  );
  final resolvedStreams = enabledSources.isNotEmpty
      ? await ref
            .read(externalSourceResolverProvider)
            .resolveStreams(
              sources: enabledSources,
              query: StreamResolutionQuery(item: baseItem),
              priorityMode: priorityMode,
            )
      : const <StreamCandidate>[];

  if (liveBundle == null) {
    if (useDemoSeed) return mockRepo.fetchDetailBundle(baseItem);
    final unavailableItem = baseItem.title.startsWith('Loading ')
        ? MediaItem(
            id: baseItem.id,
            tmdbId: baseItem.tmdbId,
            anilistId: baseItem.anilistId,
            title: baseItem.type == MediaType.anime
                ? 'Anime Metadata Unavailable'
                : 'Title Metadata Unavailable',
            type: baseItem.type,
            year: baseItem.year,
            rating: baseItem.rating,
            genres: baseItem.genres,
            qualityBadge: baseItem.qualityBadge,
            accentColors: baseItem.accentColors,
            synopsis: 'Unable to retrieve live details from the metadata provider right now. Check connection or try another entry.',
          )
        : baseItem;
    return MediaDetailBundle(
      item: unavailableItem,
      streams: resolvedStreams,
      metadataUnavailable: true,
      techSummary: resolvedStreams.isNotEmpty
          ? '${unavailableItem.qualityBadge} · ${resolvedStreams.length} Stream Mirror(s)'
          : (enabledSources.isEmpty
                ? 'No streaming sources configured yet · Metadata Unavailable'
                : '${enabledSources.length} active source(s) · No matching stream'),
    );
  }

  return MediaDetailBundle(
    item: liveBundle.item,
    collectionId: liveBundle.collectionId,
    collectionTitle: liveBundle.collectionTitle,
    collectionSubtitle: liveBundle.collectionSubtitle,
    collectionPosterUrl: liveBundle.collectionPosterUrl,
    techSummary: resolvedStreams.isNotEmpty
        ? '${liveBundle.item.qualityBadge} · ${resolvedStreams.length} Stream Mirror(s)'
        : (enabledSources.isNotEmpty
              ? '${liveBundle.item.qualityBadge} · ${enabledSources.length} Source(s) Active'
              : '${liveBundle.item.sourceLabel ?? 'Live Metadata'} · Add Source in Sources Tab'),
    cast: liveBundle.cast,
    episodes: liveBundle.episodes,
    seasons: liveBundle.seasons,
    watchOrder: liveBundle.watchOrder,
    characters: liveBundle.characters,
    recommendations: liveBundle.recommendations,
    streams: useDemoSeed && resolvedStreams.isEmpty
        ? mockRepo.fetchDetailBundle(baseItem).streams
        : resolvedStreams,
    trailerYouTubeId: liveBundle.trailerYouTubeId,
    trailerTitle: liveBundle.trailerTitle,
  );
});

/// Progressive mirror resolver yielding Wave 1 immediately and streaming Wave 2+
/// into the landscape `PS2` Sources drawer.
final liveProgressiveStreamsProvider = StreamProvider.autoDispose
    .family<List<StreamCandidate>, StreamResolutionQuery>((ref, query) {
      final sources = ref.watch(sourcesControllerProvider);
      final priorityMode = ref.watch(
        featureFlagsProvider.select((f) => f.sourcePriorityMode),
      );
      return ref
          .read(externalSourceResolverProvider)
          .resolveStreamsProgressively(
            sources: sources,
            query: query,
            priorityMode: priorityMode,
          );
    });

final collectionDetailProvider = FutureProvider.family<CollectionDetail?, int>((
  ref,
  collectionId,
) async {
  final creds = ref.watch(metadataCredentialsProvider);
  if (!creds.hasTmdbKey) return null;
  return ref
      .read(tmdbMetadataServiceProvider)
      .fetchCollectionDetail(
        collectionId: collectionId,
        apiKey: creds.tmdbApiKey,
        proxyUrl: creds.tmdbProxyUrl,
        language: creds.metadataLanguage,
      );
});

final seriesSeasonEpisodesProvider =
    FutureProvider.family<List<EpisodeItem>, ({int tmdbId, int season})>((
      ref,
      args,
    ) async {
      final creds = ref.watch(metadataCredentialsProvider);
      if (!creds.hasTmdbKey) return const [];
      return ref
          .read(tmdbMetadataServiceProvider)
          .fetchTvSeasonEpisodes(
            tvId: args.tmdbId,
            seasonNumber: args.season,
            apiKey: creds.tmdbApiKey,
            proxyUrl: creds.tmdbProxyUrl,
            language: creds.metadataLanguage,
          );
    });

final personDetailProvider = FutureProvider.family<CastPerson, String>((
  ref,
  personId,
) async {
  final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
  final mockRepo = ref.read(mockCatalogRepositoryProvider);
  final creds = ref.watch(metadataCredentialsProvider);
  if (personId.startsWith('tmdb-person-') && creds.hasTmdbKey) {
    final numeric = int.tryParse(personId.split('-').last);
    if (numeric != null) {
      final live = await ref
          .read(tmdbMetadataServiceProvider)
          .fetchPersonDetail(
            personId: numeric,
            apiKey: creds.tmdbApiKey,
            proxyUrl: creds.tmdbProxyUrl,
            language: creds.metadataLanguage,
          );
      if (live != null) return live;
    }
  }
  if (useDemoSeed) return mockRepo.fetchPerson(personId);
  return const CastPerson(
    id: 'unavailable',
    name: 'Profile Unavailable',
    role: 'Cast / Crew',
    department: 'Credits',
    bio: 'Live details require an active internet connection and TMDB key.',
  );
});

final characterDetailProvider =
    FutureProvider.family<AnimeCharacterProfile, String>((ref, charId) async {
      final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
      final mockRepo = ref.read(mockCatalogRepositoryProvider);
      if (charId.startsWith('al-char-')) {
        final numeric = int.tryParse(charId.split('-').last);
        if (numeric != null) {
          final live = await ref
              .read(anilistJikanServiceProvider)
              .fetchCharacterDetail(numeric);
          if (live != null) return live;
        }
      }
      if (useDemoSeed) return mockRepo.fetchCharacter(charId);
      return const AnimeCharacterProfile(
        id: 'unavailable',
        name: 'Character Unavailable',
        nativeName: '',
        roleLabel: 'Character',
        favoritesCount: '0 Favorites',
        bio: 'Unable to fetch character profile from AniList right now.',
      );
    });

final voiceActorDetailProvider =
    FutureProvider.family<VoiceActorProfile, String>((ref, vaId) async {
      final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
      final mockRepo = ref.read(mockCatalogRepositoryProvider);
      if (vaId.startsWith('al-va-')) {
        final numeric = int.tryParse(vaId.split('-').last);
        if (numeric != null) {
          final live = await ref
              .read(anilistJikanServiceProvider)
              .fetchVoiceActorDetail(numeric);
          if (live != null) return live;
        }
      }
      if (useDemoSeed) return mockRepo.fetchVoiceActor(vaId);
      return const VoiceActorProfile(
        id: 'unavailable',
        name: 'Voice Actor Unavailable',
        nativeName: '',
        language: 'Japanese',
        roleCountLabel: '0 Roles',
        bio: 'Unable to fetch voice actor profile from AniList right now.',
      );
    });

/// Live TMDB/AniList genre preset discover for Search Bento cards (`Sci-Fi`, `Thriller`, `4K HDR`).
final liveGenreDiscoveryProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, String>((ref, preset) async {
      final key = preset.trim();
      if (key.isEmpty) return const [];
      final creds = ref.watch(metadataCredentialsProvider);
      final tmdb = ref.read(tmdbMetadataServiceProvider);
      final anilist = ref.read(anilistJikanServiceProvider);

      final results = await Future.wait([
        creds.hasTmdbKey
            ? tmdb
                  .discoverByGenreOrPreset(
                    preset: key,
                    apiKey: creds.tmdbApiKey,
                    proxyUrl: creds.tmdbProxyUrl,
                    language: creds.metadataLanguage,
                    includeAdult: creds.includeAdult,
                  )
                  .timeout(
                    const Duration(seconds: 6),
                    onTimeout: () => const [],
                  )
            : Future.value(const <MediaItem>[]),
        if (key.toLowerCase().contains('sci-fi') ||
            key.toLowerCase().contains('action') ||
            key.toLowerCase().contains('thriller'))
          anilist
              .searchAnime(
                key,
                includeAdult: creds.includeAdult,
                proxyUrl: creds.tmdbProxyUrl,
              )
              .timeout(const Duration(seconds: 6), onTimeout: () => const [])
        else
          Future.value(const <MediaItem>[]),
      ]);

      final merged = <MediaItem>[];
      final seen = <String>{};
      for (final item in [...results[0], ...results[1]]) {
        if (seen.add(item.id)) merged.add(item);
      }
      return merged;
    });

/// Real-time remote multi-search across TMDB (Direct/DoH/Proxy) + AniList.
final liveRemoteSearchProvider = FutureProvider.autoDispose
    .family<List<MediaItem>, String>((ref, rawQuery) async {
      final query = rawQuery.trim();
      if (query.length < 2) return const [];

      // Cancellable debounce + Dio CancelToken so typing stays 60fps and aborts in-flight calls.
      var cancelled = false;
      final cancelToken = CancelToken();
      final debounce = Completer<void>();
      final timer = Timer(const Duration(milliseconds: 350), () {
        if (!debounce.isCompleted) debounce.complete();
      });
      ref.onDispose(() {
        cancelled = true;
        timer.cancel();
        if (!cancelToken.isCancelled) {
          cancelToken.cancel('Search query superseded');
        }
        if (!debounce.isCompleted) debounce.complete();
      });
      await debounce.future;
      if (cancelled) return const [];

      final creds = ref.watch(metadataCredentialsProvider);
      final tmdb = ref.read(tmdbMetadataServiceProvider);
      final anilist = ref.read(anilistJikanServiceProvider);

      Object? tmdbError;
      Object? animeError;
      var activeProviders = 0;

      Future<List<MediaItem>> runTmdb() async {
        activeProviders += 1;
        try {
          return await tmdb
              .searchMulti(
                query: query,
                apiKey: creds.tmdbApiKey,
                proxyUrl: creds.tmdbProxyUrl,
                language: creds.metadataLanguage,
                includeAdult: creds.includeAdult,
                cancelToken: cancelToken,
                throwOnNetworkError: true,
              )
              .timeout(const Duration(seconds: 6));
        } on DioException catch (e) {
          if (e.type == DioExceptionType.cancel || cancelled) return const [];
          tmdbError = e;
          return const [];
        } catch (e) {
          if (cancelled) return const [];
          tmdbError = e;
          return const [];
        }
      }

      Future<List<MediaItem>> runAnime() async {
        activeProviders += 1;
        try {
          return await anilist
              .searchAnime(
                query,
                includeAdult: creds.includeAdult,
                proxyUrl: creds.tmdbProxyUrl,
                cancelToken: cancelToken,
                throwOnNetworkError: true,
              )
              .timeout(const Duration(seconds: 6));
        } on DioException catch (e) {
          if (e.type == DioExceptionType.cancel || cancelled) return const [];
          animeError = e;
          return const [];
        } catch (e) {
          if (cancelled) return const [];
          animeError = e;
          return const [];
        }
      }

      final results = await Future.wait([
        if (creds.hasTmdbKey) runTmdb() else Future.value(const <MediaItem>[]),
        runAnime(),
      ]);

      if (cancelled) return const [];

      final allFailed =
          activeProviders > 0 &&
          (!creds.hasTmdbKey || tmdbError != null) &&
          animeError != null;
      if (allFailed) {
        throw tmdbError ?? animeError!;
      }

      final merged = <MediaItem>[];
      final seen = <String>{};
      for (final item in [...results[0], ...results[1]]) {
        if (seen.add(item.id)) merged.add(item);
      }
      return merged;
    });

MediaItem _stubFromMediaId(String mediaId, MockCatalogRepository? mockRepo) {
  if (mediaId.startsWith('al-')) {
    return MediaItem(
      id: mediaId,
      anilistId: int.tryParse(mediaId.split('-').last),
      title: 'Loading Anime...',
      type: MediaType.anime,
      year: 2025,
      rating: 0,
      genres: const ['Anime'],
      qualityBadge: 'SUB',
      accentColors: MediaItem.defaultArtworkColors,
    );
  }
  if (mediaId.startsWith('kitsu-')) {
    return MediaItem(
      id: mediaId,
      title: 'Loading Anime...',
      type: MediaType.anime,
      year: 2025,
      rating: 0,
      genres: const ['Anime'],
      qualityBadge: 'SUB',
      accentColors: MediaItem.defaultArtworkColors,
    );
  }
  if (mediaId.startsWith('tmdb-tv-') || mediaId.startsWith('tmdb-movie-')) {
    final isTv = mediaId.startsWith('tmdb-tv-');
    return MediaItem(
      id: mediaId,
      tmdbId: int.tryParse(mediaId.split('-').last),
      title: isTv ? 'Loading Series...' : 'Loading Movie...',
      type: isTv ? MediaType.series : MediaType.movie,
      year: 2025,
      rating: 0,
      genres: [isTv ? 'Series' : 'Movie'],
      qualityBadge: 'HD',
      accentColors: MediaItem.defaultArtworkColors,
    );
  }
  if (mockRepo != null) return mockRepo.fetchCatalog().first;
  return MediaItem(
    id: mediaId,
    title: 'Unavailable Title',
    type: MediaType.movie,
    year: 2025,
    rating: 0,
    genres: const ['Cinema'],
    qualityBadge: 'HD',
    accentColors: MediaItem.defaultArtworkColors,
  );
}
