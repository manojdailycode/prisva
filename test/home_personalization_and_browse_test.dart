import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/network/prisva_network_check.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/data/metadata/anilist_jikan_service.dart';
import 'package:prisva_app/data/metadata/home_sections_repository.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';
import 'package:prisva_app/domain/entities/home_section_config.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/home/browse_catalog_screen.dart';
import 'package:prisva_app/features/home/browse_pagination_controller.dart';
import 'package:prisva_app/features/home/home_screen.dart';
import 'package:prisva_app/features/onboarding/welcome_screen.dart';
import 'package:prisva_app/features/personalization/content_preferences_controller.dart';
import 'package:prisva_app/features/personalization/edit_home_sheet.dart';
import 'package:prisva_app/features/personalization/home_personalization_engine.dart';
import 'package:prisva_app/features/sources_settings/settings_subscreens.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

class _EmptySourcesNotifier extends SourcesController {
  @override
  List<SourcePluginConfig> build() => const [];
}

class _ThrowingPage2SectionsRepo extends HomeSectionsRepository {
  _ThrowingPage2SectionsRepo({
    required super.tmdb,
    required super.anilist,
    required super.mockRepo,
    required this.shouldThrowPage2,
  });

  final bool Function() shouldThrowPage2;

  @override
  Future<PaginatedMediaPage> fetchBrowsePage({
    required BrowseQueryConfig query,
    required int page,
    required MetadataCredentialsState creds,
    required bool useDemoSeed,
    List<MediaItem> fallbackPool = const [],
    String? searchText,
  }) async {
    if (page == 2 && shouldThrowPage2()) {
      throw Exception('Simulated network error on page 2');
    }
    return PaginatedMediaPage(
      items: [
        _item(
          id: page == 1 ? 'tmdb-movie-10' : 'tmdb-movie-20',
          tmdbId: page * 10,
          title: 'Page $page Movie',
          type: MediaType.movie,
        ),
      ],
      page: page,
      hasMore: page < 2,
      totalPages: 2,
    );
  }
}

class _QueuedDioAdapter implements HttpClientAdapter {
  _QueuedDioAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object payload, [int statusCode = 200]) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

MediaItem _item({
  required String id,
  required String title,
  required MediaType type,
  String? lang,
  double rating = 8.0,
  int year = 2024,
  List<String> genres = const ['Action'],
  int? voteCount,
  double? popularity,
  int? tmdbId,
  int? anilistId,
}) {
  return MediaItem(
    id: id,
    tmdbId: tmdbId,
    anilistId: anilistId,
    title: title,
    type: type,
    year: year,
    rating: rating,
    genres: genres,
    qualityBadge: '1080p',
    accentColors: const [Color(0xFF1F2937), Color(0xFF111827)],
    synopsis: 'Synopsis for $title',
    backdropUrl: 'https://image.tmdb.org/t/p/w1280/sample.jpg',
    posterUrl: 'https://image.tmdb.org/t/p/w500/sample.jpg',
    originalLanguage: lang,
    voteCount: voteCount,
    popularity: popularity,
  );
}

class _EmptyLiveCatalogNotifier extends LiveCatalogNotifier {
  @override
  Future<List<MediaItem>> build() async => const <MediaItem>[];
}

const _cachedCatalogItem = MediaItem(
  id: 'cached-title',
  title: 'Cached title',
  type: MediaType.movie,
  year: 2025,
  rating: 7,
  genres: ['Drama'],
  qualityBadge: 'HD',
  accentColors: MediaItem.defaultArtworkColors,
);

class _CachedThenEmptyLiveCatalogNotifier extends LiveCatalogNotifier {
  var _buildCount = 0;

  @override
  Future<List<MediaItem>> build() async {
    _buildCount++;
    return _buildCount == 1 ? const [_cachedCatalogItem] : const [];
  }
}

class _PendingLiveCatalogNotifier extends LiveCatalogNotifier {
  @override
  Future<List<MediaItem>> build() => Completer<List<MediaItem>>().future;
}

void main() {
  testWidgets('Home shows layout-matched skeletons while catalog loads', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureVaultProvider.overrideWithValue(InMemorySecureVault()),
          useDemoCatalogSeedProvider.overrideWithValue(false),
          liveCatalogProvider.overrideWith(_PendingLiveCatalogNotifier.new),
        ],
        child: MaterialApp(
          theme: PrisvaTokens.resolve(
            brightness: Brightness.dark,
            mood: PrisvaMood.platinum,
          ).toThemeData(),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(PrisvaPosterSkeleton), findsWidgets);
    expect(find.byType(PrisvaBrandedLoader), findsNothing);
  });

  test(
    'catalog refresh retains cached titles when live refresh is empty',
    () async {
      final container = ProviderContainer(
        overrides: [
          liveCatalogProvider.overrideWith(
            _CachedThenEmptyLiveCatalogNotifier.new,
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(liveCatalogProvider.future);
      await container.read(liveCatalogProvider.notifier).refreshCatalog();

      final refreshed = container.read(liveCatalogProvider);
      expect(refreshed.hasError, isTrue);
      expect(refreshed.valueOrNull, const [_cachedCatalogItem]);
    },
  );

  test('Locale suggestion detects Telugu, English, and safe default', () {
    expect(
      ContentPreferencesController.suggestLanguagesFromLocale(
        const Locale('te', 'IN'),
      ),
      ['te'],
    );
    expect(
      ContentPreferencesController.suggestLanguagesFromLocale(
        const Locale('en', 'US'),
      ),
      ['en'],
    );
    expect(
      ContentPreferencesController.suggestLanguagesFromLocale(
        const Locale('xx'),
      ),
      ['en'],
    );
  });

  test('ContentPreferencesController persists languages & disabled sections separately from player audio', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(contentPreferencesProvider.notifier);
    await ctrl.setPreferredLanguages(['te', 'ja']);
    await ctrl.setSectionEnabled('hidden_gems', false);

    final state = container.read(contentPreferencesProvider);
    expect(state.preferredLanguages, ['te', 'ja']);
    expect(state.hasCompletedLanguagePrompt, isTrue);
    expect(state.isSectionEnabled('hidden_gems'), isFalse);

    // Playback feature flags live separately in FeatureFlags independently
    await container
        .read(featureFlagsProvider.notifier)
        .toggleAutoSkipFiller(false);
    expect(container.read(contentPreferencesProvider).preferredLanguages, [
      'te',
      'ja',
    ]);
    expect(container.read(featureFlagsProvider).autoSkipFiller, isFalse);
  });

  test(
    'Home presets persist row groups and keep Continue Watching enabled',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final controller = container.read(contentPreferencesProvider.notifier);
      await controller.setHomePreset('anime_fan');
      var state = container.read(contentPreferencesProvider);
      expect(state.homePreset, 'anime_fan');
      expect(state.isSectionEnabled('simulcasts'), isTrue);
      expect(state.isSectionEnabled('popular_lang'), isFalse);
      expect(state.isSectionEnabled('up_next'), isTrue);

      await controller.setSectionEnabled('up_next', false);
      expect(
        container.read(contentPreferencesProvider).isSectionEnabled('up_next'),
        isTrue,
      );
      await controller.setSectionEnabled('trending', false);
      state = container.read(contentPreferencesProvider);
      expect(state.homePreset, 'custom');
      expect(state.isSectionEnabled('trending'), isFalse);
      expect(prefs.getString('prisva_home_preset_v1'), 'custom');
    },
  );

  testWidgets('Canceling Edit Home restores the previous preset', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    final theme = PrisvaTokens.resolve(
      brightness: Brightness.dark,
      mood: PrisvaMood.platinum,
    ).toThemeData();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  showEditHomeSheet(context);
                },
                child: const Text('Open Home editor'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Home editor'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Minimal'));
    await tester.tap(find.text('Minimal'));
    await tester.pumpAndSettle();
    expect(container.read(contentPreferencesProvider).homePreset, 'minimal');

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(container.read(contentPreferencesProvider).homePreset, 'balanced');
    expect(
      container.read(contentPreferencesProvider).disabledSectionIds,
      isEmpty,
    );
  });

  test('HomePersonalizationEngine scores taste, builds multi-category Hero, hidden gems, and deduplicates rows', () {
    final movies = List.generate(
      4,
      (i) => _item(
        id: 'tmdb-m-$i',
        tmdbId: 100 + i,
        title: 'Movie $i',
        type: MediaType.movie,
        lang: i == 0 ? 'te' : 'en',
        rating: 7.5 + i * 0.2,
        genres: i == 0 ? const ['Sci-Fi', 'Action'] : const ['Drama'],
        voteCount: i == 1 ? 450 : 12000,
        popularity: 90,
      ),
    );
    final series = [
      _item(
        id: 'tmdb-tv-1',
        tmdbId: 201,
        title: 'Series One',
        type: MediaType.series,
        lang: 'en',
        rating: 8.7,
      ),
    ];
    final anime = [
      _item(
        id: 'al-1',
        anilistId: 301,
        title: 'Anime One',
        type: MediaType.anime,
        lang: 'ja',
        rating: 8.9,
      ),
    ];

    final prefs = const ContentPreferencesState(
      preferredLanguages: ['te'],
      disabledSectionIds: ['upcoming'],
    );
    final taste = UserTasteProfile(
      preferredLanguages: const ['te'],
      topGenres: const ['Sci-Fi'],
      watchedMediaIds: const {},
      lastWatchedSeed: movies.first,
    );

    final slides = HomePersonalizationEngine.buildHeroSlides(
      [...movies, ...series, ...anime],
      mode: MediaType.all,
      profile: taste,
      maxSlides: 5,
    );
    expect(slides.length, 5);
    expect(slides.map((s) => s.type).toSet(), {
      MediaType.movie,
      MediaType.series,
      MediaType.anime,
    });

    final ranked = HomePersonalizationEngine.rankForYou(movies, taste);
    expect(ranked.first.id, 'tmdb-m-0'); // Boosted by 'te' + 'Sci-Fi'

    final gems = HomePersonalizationEngine.deriveHiddenGems(movies);
    expect(gems.map((e) => e.id), ['tmdb-m-1']);

    final deduped = HomePersonalizationEngine.deduplicateForRow(movies, [
      {'tmdb-m-0', 'tmdb-m-2'},
    ], minItemsToKeep: 2);
    expect(deduped.length, 2);
    expect(deduped.any((i) => i.id == 'tmdb-m-0'), isFalse);

    final movieSections = HomePersonalizationEngine.buildHomeSections(
      mode: MediaType.movie,
      contentPrefs: prefs,
      taste: taste,
      hasTmdbKey: true,
    );
    expect(movieSections.length, greaterThanOrEqualTo(8));
    expect(
      movieSections.any((s) => s.type == HomeSectionType.popularByLanguage),
      isTrue,
    );
    expect(
      movieSections.any((s) => s.type == HomeSectionType.upcoming),
      isFalse,
    );

    final animeSections = HomePersonalizationEngine.buildHomeSections(
      mode: MediaType.anime,
      contentPrefs: prefs,
      taste: taste,
      hasTmdbKey: false,
    );
    expect(
      animeSections.any((s) => s.type == HomeSectionType.seasonalAnime),
      isTrue,
    );

    final minimalAnimeSections = HomePersonalizationEngine.buildHomeSections(
      mode: MediaType.anime,
      contentPrefs: const ContentPreferencesState(
        disabledSectionIds: [
          'for_you',
          'popular_lang',
          'because_watched',
          'simulcasts',
          'top_rated',
          'hidden_gems',
          'upcoming',
          'new_releases',
          'genre_spotlight',
        ],
      ),
      taste: taste,
      hasTmdbKey: false,
    );
    expect(minimalAnimeSections.map((section) => section.id), [
      'anime_trending',
    ]);
  });

  test('TmdbMetadataService.discoverCatalogPage parses language/votes/pagination and AniListJikanService falls back to Jikan', () async {
    final tmdbDio = Dio();
    RequestOptions? capturedTmdbReq;
    tmdbDio.httpClientAdapter = _QueuedDioAdapter((opts) async {
      capturedTmdbReq = opts;
      return _jsonResponse({
        'page': 2,
        'total_pages': 5,
        'results': [
          {
            'id': 999,
            'title': 'Kalki 2898 AD',
            'release_date': '2024-06-27',
            'vote_average': 7.9,
            'vote_count': 420,
            'popularity': 180.5,
            'original_language': 'te',
            'genre_ids': [28, 878],
            'poster_path': '/poster.jpg',
            'backdrop_path': '/bd.jpg',
          },
        ],
      });
    });

    final tmdb = TmdbMetadataService(ResilientDioClient(dio: tmdbDio));
    final tmdbPage = await tmdb.discoverCatalogPage(
      query: BrowseQueryConfig.fromSlug(
        'movies',
        languageCode: 'te',
        genre: 'Action',
        sortOverride: BrowseSortMode.topRated,
      ),
      apiKey: 'a1b2c3d4e5f60718293a4b5c6d7e8f90',
      page: 2,
    );
    expect(
      capturedTmdbReq?.uri.queryParameters['with_original_language'],
      'te',
    );
    expect(capturedTmdbReq?.uri.queryParameters['with_genres'], '28');
    expect(tmdbPage.hasMore, isTrue);
    expect(tmdbPage.items.single.originalLanguage, 'te');
    expect(tmdbPage.items.single.voteCount, 420);

    final animeDio = Dio();
    animeDio.httpClientAdapter = _QueuedDioAdapter((opts) async {
      if (opts.uri.host == 'graphql.anilist.co') {
        throw DioException.connectionTimeout(
          requestOptions: opts,
          timeout: const Duration(seconds: 2),
        );
      }
      return _jsonResponse({
        'pagination': {'has_next_page': false, 'last_visible_page': 1},
        'data': [
          {
            'mal_id': 52991,
            'title_english': 'Frieren: Beyond Journey\'s End',
            'year': 2023,
            'score': 9.1,
            'members': 950000,
            'episodes': 28,
            'synopsis': 'Elf mage journey.',
            'genres': [
              {'name': 'Adventure'},
            ],
            'images': {
              'jpg': {'large_image_url': 'https://cdn.myanimelist.net/a.jpg'},
            },
          },
        ],
      });
    });
    final anilist = AniListJikanService(ResilientDioClient(dio: animeDio));
    final animePage = await anilist.discoverAnimePage(
      query: BrowseQueryConfig.fromSlug('anime'),
      page: 1,
    );
    expect(animePage.items.length, 1);
    expect(animePage.items.first.originalLanguage, 'ja');
  });

  test('HomeSectionsRepository blends Case D sparse language rows and BrowsePaginationNotifier handles paging & error retry', () async {
    var callCount = 0;
    final tmdbDio = Dio();
    tmdbDio.httpClientAdapter = _QueuedDioAdapter((opts) async {
      callCount++;
      final lang = opts.uri.queryParameters['with_original_language'];
      final page = int.tryParse(opts.uri.queryParameters['page'] ?? '1') ?? 1;
      if (lang == 'te') {
        // Sparse (< 4 items) triggers Case D fallback blend in HomeSectionsRepository
        return _jsonResponse({
          'page': 1,
          'total_pages': 1,
          'results': [
            {
              'id': 1,
              'title': 'RRR',
              'release_date': '2022-03-24',
              'vote_average': 8.2,
              'vote_count': 1200,
              'original_language': 'te',
              'genre_ids': [28],
            },
          ],
        });
      }
      if (page == 2 && callCount <= 5) {
        return _jsonResponse({'status_message': 'Transient'}, 500);
      }
      return _jsonResponse({
        'page': page,
        'total_pages': 3,
        'results': [
          {
            'id': page == 1 ? 10 : 20,
            'title': page == 1 ? 'Page One Movie' : 'Page Two Movie',
            'release_date': '2024-05-01',
            'vote_average': 8.1,
            'vote_count': 600,
            'original_language': 'en',
            'genre_ids': [28],
          },
        ],
      });
    });

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final vault = InMemorySecureVault();
    const sampleHexV3Key = 'a1b2c3d4e5f60718293a4b5c6d7e8f90';

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        secureVaultProvider.overrideWithValue(vault),
        resilientDioClientProvider.overrideWithValue(
          ResilientDioClient(dio: tmdbDio),
        ),
        tmdbMetadataServiceProvider.overrideWithValue(
          TmdbMetadataService(ResilientDioClient(dio: tmdbDio)),
        ),
      ],
    );
    addTearDown(container.dispose);

    // Save & verify 32-char hex v3 credential via mocked Dio adapter
    await vault.write('prisva_tmdb_api_credential', sampleHexV3Key);
    await container
        .read(metadataCredentialsProvider.notifier)
        .saveAndVerify(rawKey: sampleHexV3Key);

    final repo = container.read(homeSectionsRepositoryProvider);
    final langSection = HomeSectionConfig(
      id: 'pop_lang',
      title: 'Popular in Telugu',
      type: HomeSectionType.popularByLanguage,
      categoryMode: MediaType.movie,
      languageCode: 'te',
      browseQuery: BrowseQueryConfig.fromSlug('movies', languageCode: 'te'),
    );
    final pool = [
      _item(
        id: 'tmdb-m-fallback-1',
        tmdbId: 500,
        title: 'Universal Hit 1',
        type: MediaType.movie,
        lang: 'en',
      ),
      _item(
        id: 'tmdb-m-fallback-2',
        tmdbId: 501,
        title: 'Universal Hit 2',
        type: MediaType.movie,
        lang: 'en',
      ),
    ];

    final resolved = await repo.resolveSectionItems(
      section: langSection,
      baseCatalog: pool,
      taste: const UserTasteProfile(
        preferredLanguages: ['te'],
        topGenres: [],
        watchedMediaIds: {},
      ),
      creds: container.read(metadataCredentialsProvider),
      useDemoSeed: false,
    );
    expect(resolved.any((i) => i.title == 'RRR'), isTrue);
    expect(resolved.any((i) => i.title == 'Universal Hit 1'), isTrue);

    // Test BrowsePaginationNotifier paging + retry without losing page 1
    callCount = 0;
    repo.clearCache();
    final query = BrowseQueryConfig(
      id: 'movies_p',
      title: 'Trending Movies',
      categorySlug: 'movies',
      sourceKind: BrowseSourceKind.tmdbDiscoverMovie,
      mediaType: MediaType.movie,
    );
    final sub = container.listen(browsePaginationProvider(query), (_, _) {});
    addTearDown(sub.close);
    final notifier = container.read(browsePaginationProvider(query).notifier);
    callCount = 10;
    await notifier.refresh();
    expect(
      container.read(browsePaginationProvider(query)).items.map((e) => e.id),
      ['tmdb-movie-10'],
    );
    expect(container.read(browsePaginationProvider(query)).hasMore, isTrue);
    await notifier.loadMore();
    expect(
      container.read(browsePaginationProvider(query)).items.map((e) => e.id),
      ['tmdb-movie-10', 'tmdb-movie-20'],
    );

    // Verify BrowsePaginationNotifier preserves page 1 & recovers cleanly on retryLoadMore
    var throwOnPage2 = true;
    final repoErrorContainer = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        secureVaultProvider.overrideWithValue(vault),
        homeSectionsRepositoryProvider.overrideWithValue(
          _ThrowingPage2SectionsRepo(
            tmdb: TmdbMetadataService(ResilientDioClient(dio: tmdbDio)),
            anilist: AniListJikanService(ResilientDioClient(dio: tmdbDio)),
            mockRepo: container.read(homeSectionsRepositoryProvider).mockRepo,
            shouldThrowPage2: () => throwOnPage2,
          ),
        ),
      ],
    );
    addTearDown(repoErrorContainer.dispose);
    await repoErrorContainer
        .read(metadataCredentialsProvider.notifier)
        .saveAndVerify(rawKey: sampleHexV3Key);
    final errSub = repoErrorContainer.listen(
      browsePaginationProvider(query),
      (_, _) {},
    );
    addTearDown(errSub.close);
    final errNotifier = repoErrorContainer.read(
      browsePaginationProvider(query).notifier,
    );
    await errNotifier.refresh();
    await errNotifier.loadMore();
    expect(
      repoErrorContainer
          .read(browsePaginationProvider(query))
          .items
          .map((e) => e.id),
      ['tmdb-movie-10'],
    );
    expect(
      repoErrorContainer.read(browsePaginationProvider(query)).loadMoreError,
      isNotNull,
    );
    throwOnPage2 = false;
    await errNotifier.retryLoadMore();
    expect(
      repoErrorContainer
          .read(browsePaginationProvider(query))
          .items
          .map((e) => e.id),
      ['tmdb-movie-10', 'tmdb-movie-20'],
    );
    expect(
      repoErrorContainer.read(browsePaginationProvider(query)).loadMoreError,
      isNull,
    );
  });

  testWidgets(
    'WelcomeScreen suggests OS locale language cleanly and Skip · Universal stores empty language preference',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final router = GoRouter(
        initialLocation: '/welcome',
        routes: [
          GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('Home Landed')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp.router(
            locale: const Locale('en', 'US'),
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Choose your preferred content languages'),
        findsOneWidget,
      );
      expect(find.text('Recommended'), findsOneWidget);

      await tester.ensureVisible(find.text('Skip · Universal'));
      await tester.tap(find.text('Skip · Universal'));
      await tester.pumpAndSettle();

      expect(find.text('Home Landed'), findsOneWidget);
      expect(prefs.getStringList('prisva_content_languages_v1'), isEmpty);
      expect(prefs.getBool('prisva_lang_prompt_done_v1'), isTrue);
    },
  );

  testWidgets(
    'HomeScreen switches dedicated category rows cleanly and renders honest Hero CTA at 320px',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
            useDemoCatalogSeedProvider.overrideWithValue(true),
            sourcesControllerProvider.overrideWith(_EmptySourcesNotifier.new),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('View Details'), findsWidgets);
      expect(find.text('Play'), findsNothing);

      // The visible category row switches modes directly.
      final homeContainer = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
        listen: false,
      );
      expect(homeContainer.read(homeModeFilterProvider), MediaType.all);
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Movies'));
      await tester.pumpAndSettle();

      expect(homeContainer.read(homeModeFilterProvider), MediaType.movie);
      expect(find.text('Action'), findsOneWidget);
      expect(find.text('Upcoming'), findsOneWidget);
    },
  );

  testWidgets(
    'ContentPreferencesScreen and BrowseCatalogScreen render cleanly with interactive filters at 320px',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
            useDemoCatalogSeedProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const ContentPreferencesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('తెలుగు · Telugu'));
      await tester.pumpAndSettle();
      expect(find.text('Prioritizing: Telugu'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
            useDemoCatalogSeedProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const BrowseCatalogScreen(category: 'movies'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Trending Movies'), findsOneWidget);
      expect(find.byIcon(Icons.search_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Filter Trending Movies...'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
            useDemoCatalogSeedProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: BrowseCatalogScreen(
              key: const ValueKey('discover-root'),
              category: 'all',
              initialQuery: BrowseQueryConfig.fromSlug(
                'all',
                titleOverride: 'Discover',
              ),
              isRootDestination: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Discover'), findsOneWidget);
      expect(find.bySemanticsLabel('Profile and settings'), findsOneWidget);
    },
  );

  test(
    'PrisvaNetworkCheck classifies offline vs timeout vs HTTP failures cleanly',
    () {
      expect(
        PrisvaNetworkCheck.classifyError(null, internetReachable: false),
        PrisvaNetworkFailureKind.noInternet,
      );
      expect(
        PrisvaNetworkCheck.classifyError(
          DioException.connectionTimeout(
            requestOptions: RequestOptions(path: '/'),
            timeout: const Duration(seconds: 2),
          ),
          internetReachable: true,
        ),
        PrisvaNetworkFailureKind.timeoutOrBlocked,
      );
      expect(
        PrisvaNetworkCheck.classifyError(
          DioException.connectionError(
            requestOptions: RequestOptions(path: '/'),
            reason: 'offline',
          ),
          internetReachable: true,
        ),
        PrisvaNetworkFailureKind.noInternet,
      );
    },
  );

  testWidgets(
    'PrisvaBrandedLoader, PrisvaStatusView, and offline HomeScreen render cleanly with retry actions at 320px',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Offline HomeScreen (production default, zero demo seeds) surfaces Internet Check & Retry
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
            liveCatalogProvider.overrideWith(_EmptyLiveCatalogNotifier.new),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Check Your Internet Connection'), findsOneWidget);
      expect(find.text('Check & Retry'), findsOneWidget);
      expect(find.text('Open Downloads'), findsOneWidget);

      // 2. PrisvaBrandedLoader renders brand prism & title cleanly
      await tester.pumpWidget(
        MaterialApp(
          theme: PrisvaTokens.resolve(
            brightness: Brightness.light,
            mood: PrisvaMood.platinum,
          ).toThemeData(),
          home: const Scaffold(
            body: PrisvaBrandedLoader(
              title: 'Loading Live Catalog',
              subtitle: 'TMDB · AniList',
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Loading Live Catalog'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);

      // 3. PrisvaStatusView invokes Try Again callback
      var retried = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: PrisvaStatusView(
                    icon: Icons.wifi_off_rounded,
                    showBrandEmblem: true,
                    title: 'Check Connection',
                    message: 'Tap Try Again once online.',
                    primaryLabel: 'Try Again',
                    onPrimaryTap: () => retried = true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Try Again'));
      expect(retried, isTrue);
    },
  );
}
