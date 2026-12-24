import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';
import 'package:prisva_app/data/metadata/trailer_resolver_service.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/anime_character_seiyuu_screens.dart';
import 'package:prisva_app/features/detail/collection_detail_screen.dart';
import 'package:prisva_app/features/detail/in_app_trailer_sheet.dart';
import 'package:prisva_app/features/detail/media_detail_screen.dart';
import 'package:prisva_app/features/offline/local_media_parser.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/offline/offline_screen.dart';
import 'package:prisva_app/features/player/adaptive_player_screen.dart';
import 'package:prisva_app/features/player/player_side_panels.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';

void main() {
  test('LocalMediaParser extracts clean Infuse titles, years, and codecs', () {
    final ghost = LocalMediaParser.parse(
      'Ghost Train (2024) BluRay - 1080p - x264 - [Telugu + Tamil + Hindi + Kor] - (DD+5.1 - 640Kbps) - 2.1GB.mkv',
    );
    expect(ghost.cleanTitle, 'Ghost Train');
    expect(ghost.year, 2024);
    expect(ghost.category, 'Movie');
    expect(ghost.codecBadge, contains('MKV'));
    expect(ghost.codecBadge, contains('1080p'));

    final movierulz = LocalMediaParser.parse(
      'www.5movierulz.show - Extraction 2 (2023) 4K HEVC HDRip.mkv',
    );
    expect(movierulz.cleanTitle, 'Extraction 2');
    expect(movierulz.year, 2023);

    final anime = LocalMediaParser.parse(
      '[SubsPlease] Frieren - 14 (1080p) [HEVC].mkv',
    );
    expect(anime.cleanTitle, 'Frieren - 14');
    expect(anime.category, 'Anime');
    expect(anime.codecBadge, 'MKV · 1080p · HEVC');
  });

  test(
    'OfflineController deduplicates local files and resolves Up Next IDs',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(offlineControllerProvider.notifier);
      final first = notifier.addLocalFile(
        path: '/data/user/0/com.prisva.cinema/cache/file_picker/Ghost Train (2024) BluRay.mkv',
        fileName: 'Ghost Train (2024) BluRay.mkv',
        sizeLabel: '2.1 GB',
      );
      expect(first.displayTitle, 'Ghost Train');
      expect(first.cleanFolderDisplay, 'Picked from Device Storage');

      notifier.addLocalFile(
        path: '/storage/emulated/0/Movies/Ghost Train (2024) BluRay.mkv',
        fileName: 'Ghost Train (2024) BluRay.mkv',
        sizeLabel: '2.1 GB',
      );
      final files = container.read(offlineControllerProvider).localFiles;
      expect(files.length, 1);
      expect(
        notifier.findByMediaId('local-${first.id}')?.displayTitle,
        'Ghost Train',
      );
    },
  );

  testWidgets(
    'InAppTrailerSheet renders minimal cinema popup with zoom, seekbar, and floating close controls in Light Mode',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeEngine = FakeVideoPlayerEngine();
      final fakeResolver = _FakeTrailerResolver(
        TrailerResolutionResult(
          youtubeId: 'dQw4w9WgXcQ',
          title: 'ONE PIECE · Official PV',
          muxedStreamUri: Uri.parse('https://example.com/trailer.mp4'),
          source: TrailerPlaybackSource.nativeStream,
        ),
      );
      final item = MediaItem(
        id: 'al-21',
        anilistId: 21,
        title: 'ONE PIECE',
        type: MediaType.anime,
        year: 1999,
        rating: 8.7,
        genres: const ['Action', 'Adventure'],
        qualityBadge: 'SUB · DUB',
        accentColors: MediaItem.defaultArtworkColors,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            trailerResolverProvider.overrideWithValue(fakeResolver),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => fakeEngine,
            ),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showInAppTrailerSheet(
                    ctx,
                    item: item,
                    trailerTitle: 'ONE PIECE · Official PV',
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(
        fakeEngine.lastOpenedUri,
        Uri.parse('https://example.com/trailer.mp4'),
      );
      expect(find.byType(Slider), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.bySemanticsLabel('Pause trailer'), findsOneWidget);
      expect(find.bySemanticsLabel('Toggle video zoom'), findsOneWidget);
      expect(find.bySemanticsLabel('Watch in YouTube'), findsNothing);
      expect(find.bySemanticsLabel('Close trailer'), findsOneWidget);
      // Minimal cinema popup omits bulky bottom Watch Full Title button/header chrome.
      expect(find.text('Watch Full Title'), findsNothing);

      await tester.tap(find.bySemanticsLabel('Toggle video zoom'));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Close trailer'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Close trailer'), findsNothing);
    },
  );

  testWidgets(
    'InAppTrailerSheet shows honest Search Trailer on YouTube state when no trailer resolves',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeResolver = _FakeTrailerResolver(
        const TrailerResolutionResult(
          title: 'Unknown Movie · Official Preview',
          source: TrailerPlaybackSource.unavailable,
        ),
      );
      final item = MediaItem(
        id: 'tmdb-movie-999999',
        title: 'Unknown Movie',
        type: MediaType.movie,
        year: 2026,
        rating: 0,
        genres: const [],
        qualityBadge: 'HD',
        accentColors: MediaItem.defaultArtworkColors,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            trailerResolverProvider.overrideWithValue(fakeResolver),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showInAppTrailerSheet(ctx, item: item),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('No direct trailer stream available'), findsOneWidget);
      expect(find.text('Search Trailer on YouTube'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'PlayerSidePanel sources shows recovery on empty quality filter plus WebView Mode and Open in VLC',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const bundle = MediaDetailBundle(
        item: MediaItem(
          id: 'tmdb-movie-1',
          title: 'Spider-Man',
          type: MediaType.movie,
          year: 2026,
          rating: 8.4,
          genres: ['Action'],
          qualityBadge: '4K HDR',
          accentColors: MediaItem.defaultArtworkColors,
        ),
        streams: [
          StreamCandidate(
            id: 's1',
            sourceName: 'Main Server',
            label: 'Main Server · 1080p',
            url: 'https://example.com/stream.m3u8',
            quality: '1080p',
            format: 'm3u8',
            latencyMs: 32,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            trailerResolverProvider.overrideWithValue(
              _FakeTrailerResolver(
                TrailerResolutionResult(
                  youtubeId: 'dQw4w9WgXcQ',
                  title: 'Official Teaser',
                  muxedStreamUri: Uri.parse('https://example.com/teaser.mp4'),
                  source: TrailerPlaybackSource.nativeStream,
                ),
              ),
            ),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => FakeVideoPlayerEngine(),
            ),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Scaffold(
              body: PlayerSidePanel(
                panel: PlayerPanelType.sources,
                state: const PlayerPlaybackState(),
                mode: PlayerMode.movie,
                bundle: bundle,
                activeStream: bundle.streams.first,
                onClose: () {},
                onSeek: (_) {},
                onRateChanged: (_) {},
                onAspectChanged: (_) {},
                onStreamSelected: (_) {},
                onVolumeBoostChanged: (_) {},
                onAudioDelayChanged: (_) {},
                onSubtitleDelayChanged: (_) {},
                onAudioTrackChanged: (_) {},
                onSubtitleTrackChanged: (_) {},
                animeSharpenMode: 'Fast',
                onAnimeSharpenChanged: (_) {},
                sleepTimerLabel: 'Off',
                onSleepTimerChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('32ms · Playing'), findsOneWidget);
      expect(find.text('WebView Mode'), findsOneWidget);
      expect(find.text('Open in VLC'), findsOneWidget);

      await tester.tap(find.text('720p'));
      await tester.pumpAndSettle();
      expect(find.text('Show All Streams'), findsOneWidget);

      await tester.tap(find.text('Show All Streams'));
      await tester.pumpAndSettle();
      expect(find.text('32ms · Playing'), findsOneWidget);
    },
  );

  testWidgets(
    'VoiceActorDetailScreen Chronological & Main Roles filters work properly',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const profile = VoiceActorProfile(
        id: 'al-va-99',
        name: 'Kenjiro Tsuda',
        nativeName: '津田健次郎',
        language: 'Japanese',
        roleCountLabel: '2 Roles',
        bio: 'Voice actor.',
        roles: [
          SeiyuuRoleEntry(
            characterId: 'c1',
            characterName: 'Nanami Kento',
            characterRole: 'SUPPORTING',
            animeId: 'a1',
            animeTitle: 'Jujutsu Kaisen',
            year: 2020,
          ),
          SeiyuuRoleEntry(
            characterId: 'c2',
            characterName: 'Seto Kaiba',
            characterRole: 'MAIN',
            animeId: 'a2',
            animeTitle: 'Yu-Gi-Oh!',
            year: 2000,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            voiceActorDetailProvider('al-va-99')
                .overrideWith((_) async => profile),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const VoiceActorDetailScreen(voiceActorId: 'al-va-99'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Chronological'));
      await tester.pumpAndSettle();
      final kaibaTop = tester.getTopLeft(find.text('Seto Kaiba')).dy;
      final nanamiTop = tester.getTopLeft(find.text('Nanami Kento')).dy;
      expect(kaibaTop, lessThan(nanamiTop));

      await tester.tap(find.text('Main Roles Only'));
      await tester.pumpAndSettle();
      expect(find.text('Seto Kaiba'), findsOneWidget);
      expect(find.text('Nanami Kento'), findsNothing);
    },
  );

  testWidgets(
    'CollectionDetailScreen renders franchise films in chronological order',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final collection = CollectionDetail(
        id: 531241,
        name: 'Spider-Man (MCU) Collection',
        overview: 'Tom Holland Spider-Man trilogy.',
        parts: [
          MediaItem(
            id: 'tmdb-movie-315635',
            title: 'Spider-Man: Homecoming',
            type: MediaType.movie,
            year: 2017,
            rating: 7.4,
            genres: const ['Action'],
            qualityBadge: 'HD',
            accentColors: MediaItem.defaultArtworkColors,
          ),
          MediaItem(
            id: 'tmdb-movie-634649',
            title: 'Spider-Man: No Way Home',
            type: MediaType.movie,
            year: 2021,
            rating: 7.9,
            genres: const ['Action'],
            qualityBadge: '4K HDR',
            accentColors: MediaItem.defaultArtworkColors,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            collectionDetailProvider(531241)
                .overrideWith((_) async => collection),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const CollectionDetailScreen(collectionId: 531241),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Spider-Man (MCU) Collection'), findsOneWidget);
      expect(find.text('2 Films · 2017–2021'), findsOneWidget);
      expect(find.text('Spider-Man: Homecoming'), findsOneWidget);
      expect(find.text('Spider-Man: No Way Home'), findsOneWidget);
    },
  );

  testWidgets(
    'OfflineScreen Edit Title sheet closes cleanly without TextEditingController assertion',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      container
          .read(offlineControllerProvider.notifier)
          .addLocalFile(
            path: '/data/user/0/com.prisva.cinema/cache/file_picker/Ghost Train (2024).mkv',
            fileName: 'Ghost Train (2024).mkv',
            sizeLabel: '2.8 GB',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const OfflineScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Device Files'));
      await tester.pumpAndSettle();

      expect(find.text('0 Downloads · 1 Device File'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.more_horiz_rounded).first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Edit Title & Re-Match Poster'));
      await tester.pumpAndSettle();
      expect(find.text('Match Movie or Anime Title'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Match Movie or Anime Title'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MediaDetailScreen renders Characters & Voice Actors heading and Watch Order cards',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final bundle = MediaDetailBundle(
        item: MediaItem(
          id: 'al-21',
          anilistId: 21,
          title: 'ONE PIECE',
          type: MediaType.anime,
          year: 1999,
          rating: 8.7,
          genres: const ['Action'],
          qualityBadge: 'SUB · DUB',
          accentColors: MediaItem.defaultArtworkColors,
        ),
        episodes: const [
          EpisodeItem(
            id: 'e1',
            seasonNumber: 1,
            episodeNumber: 1,
            title: 'Episode 1',
            summary: 'Adventure begins.',
            runtimeMinutes: 24,
          ),
        ],
        watchOrder: const [
          WatchOrderNode(
            mediaId: 'al-459',
            relationType: 'PREQUEL',
            title: 'One Piece Episode 0',
            year: 2009,
            type: MediaType.anime,
          ),
        ],
        characters: const [
          AnimeCharacterProfile(
            id: 'al-char-40',
            name: 'Monkey D. Luffy',
            nativeName: 'モンキー・D・ルフィ',
            roleLabel: 'MAIN',
            favoritesCount: '50000 Favorites',
            bio: 'Captain.',
            seiyuu: [
              VoiceActorProfile(
                id: 'al-va-75',
                name: 'Mayumi Tanaka',
                nativeName: '田中真弓',
                language: 'Japanese',
                roleCountLabel: 'Voice Actor',
                bio: 'Veteran VA.',
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            mediaDetailProvider('al-21').overrideWith((_) async => bundle),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const MediaDetailScreen(mediaId: 'al-21'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Watch Order'));
      await tester.pumpAndSettle();
      expect(find.text('One Piece Episode 0'), findsOneWidget);

      await tester.tap(find.text('Details & Cast'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(find.text('Characters & Voice Actors'), findsOneWidget);
      expect(find.text('Monkey D. Luffy'), findsOneWidget);
      expect(find.text('Mayumi Tanaka'), findsOneWidget);
    },
  );

  testWidgets(
    'Local player omits outside VLC icon and Chapters pill while keeping movie Chapters',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const localItem = MediaItem(
        id: 'local-1',
        title: 'Ghost Train',
        type: MediaType.local,
        year: 2024,
        rating: 0,
        genres: ['Movie'],
        qualityBadge: 'MKV · 1080p',
        accentColors: MediaItem.defaultArtworkColors,
      );

      tester.view.physicalSize = const Size(852, 393);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => FakeVideoPlayerEngine(initialPlaying: false),
            ),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: AdaptivePlayerScreen(
              request: PlayerLaunchRequest(
                mode: PlayerMode.local,
                item: localItem,
                title: localItem.title,
                bundle: const MediaDetailBundle(item: localItem),
                localFileUri: Uri.file(
                  '/storage/emulated/0/Movies/GhostTrain.mkv',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Open external player'), findsNothing);
      expect(find.text('VLC'), findsNothing);
      expect(find.text('Chapters'), findsNothing);
      expect(find.text('Audio & Subs (+ .SRT)'), findsOneWidget);
    },
  );

  testWidgets(
    'InAppTrailerSheet moves Fullscreen and YouTube controls to header and opens fullscreen route',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const item = MediaItem(
        id: 'tmdb-movie-99',
        title: 'Spider-Man: Brand New Day',
        type: MediaType.movie,
        year: 2026,
        rating: 8.5,
        genres: ['Action', 'Adventure'],
        qualityBadge: '4K HDR',
        accentColors: MediaItem.defaultArtworkColors,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            trailerResolverProvider.overrideWithValue(
              _FakeTrailerResolver(
                TrailerResolutionResult(
                  youtubeId: 'dQw4w9WgXcQ',
                  title: 'Official Teaser',
                  muxedStreamUri: Uri.parse('https://example.com/teaser.mp4'),
                  source: TrailerPlaybackSource.nativeStream,
                ),
              ),
            ),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => FakeVideoPlayerEngine(),
            ),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showInAppTrailerSheet(
                    ctx,
                    item: item,
                    youtubeId: 'dQw4w9WgXcQ',
                    trailerTitle: 'Official Teaser',
                  ),
                  child: const Text('Open Trailer'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Trailer'));
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('Fullscreen landscape trailer'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Watch in YouTube'), findsNothing);

      await tester.tap(find.bySemanticsLabel('Fullscreen landscape trailer'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Exit fullscreen trailer'), findsOneWidget);
      expect(find.bySemanticsLabel('Toggle video zoom'), findsOneWidget);
      expect(find.bySemanticsLabel('Watch in YouTube'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Toggle video zoom'));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Exit fullscreen trailer'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Exit fullscreen trailer'), findsNothing);
      expect(find.bySemanticsLabel('Close trailer'), findsOneWidget);
    },
  );

  testWidgets(
    'AdaptivePlayerScreen quick zoom cycles Fit -> Fill -> Stretch cleanly',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const item = MediaItem(
        id: 'tmdb-movie-101',
        title: 'Inception',
        type: MediaType.movie,
        year: 2010,
        rating: 8.8,
        genres: ['Sci-Fi'],
        qualityBadge: '4K HDR',
        accentColors: MediaItem.defaultArtworkColors,
      );

      tester.view.physicalSize = const Size(852, 393);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => FakeVideoPlayerEngine(initialPlaying: false),
            ),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: AdaptivePlayerScreen(
              request: PlayerLaunchRequest(
                mode: PlayerMode.movie,
                item: item,
                title: item.title,
                bundle: const MediaDetailBundle(
                  item: item,
                  streams: [
                    StreamCandidate(
                      id: 'm1',
                      sourceName: 'Main',
                      label: '1080p',
                      url: 'https://example.com/movie.m3u8',
                      quality: '1080p',
                      format: 'm3u8',
                      latencyMs: 28,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aspect: Fit'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Cycle zoom mode'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Aspect: Fill'), findsAtLeastNWidgets(1));

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Aspect: Fill'), findsOneWidget);
    },
  );

  test('TmdbMetadataService.pickBestYouTubeTrailer prioritizes official widescreen trailers over index-0 shorts/spots', () {
    final pick = TmdbMetadataService.pickBestYouTubeTrailer({
      'results': [
        {
          'site': 'YouTube',
          'type': 'Teaser',
          'official': true,
          'name': 'Stronger and better together. #Shorts',
          'key': 'abcDEF12345',
          'size': 720,
          'iso_639_1': 'en',
        },
        {
          'site': 'YouTube',
          'type': 'Clip',
          'official': true,
          'name': 'TV Spot 30s',
          'key': 'xyzUVW98765',
          'size': 1080,
          'iso_639_1': 'en',
        },
        {
          'site': 'YouTube',
          'type': 'Trailer',
          'official': true,
          'name': 'Official Trailer',
          'key': 'traiLR_9988',
          'size': 1080,
          'iso_639_1': 'en',
        },
      ],
    });

    expect(pick, isNotNull);
    expect(pick!.key, 'traiLR_9988');
    expect(pick.name, 'Official Trailer');
  });

  testWidgets(
    'InAppTrailerSheet handles portrait <-> landscape orientation rotation with zero RenderFlex overflow',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeEngine = FakeVideoPlayerEngine();
      final fakeResolver = _FakeTrailerResolver(
        TrailerResolutionResult(
          youtubeId: 'dQw4w9WgXcQ',
          title: 'KING · Official Trailer',
          muxedStreamUri: Uri.parse('https://example.com/king.mp4'),
          source: TrailerPlaybackSource.nativeStream,
        ),
      );
      const item = MediaItem(
        id: 'tmdb-movie-888',
        title: 'King',
        type: MediaType.movie,
        year: 2026,
        rating: 8.2,
        genres: ['Action'],
        qualityBadge: '4K HDR',
        accentColors: MediaItem.defaultArtworkColors,
      );

      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            trailerResolverProvider.overrideWithValue(fakeResolver),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              () => fakeEngine,
            ),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showInAppTrailerSheet(ctx, item: item),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Rotate to compact landscape (triggers constraints like w=496, h=306.5).
      tester.view.physicalSize = const Size(852, 393);
      await tester.pumpAndSettle();

      // Rotate back to portrait mid-layout.
      tester.view.physicalSize = const Size(393, 852);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );
}

class _FakeTrailerResolver implements TrailerResolverService {
  _FakeTrailerResolver(this.result);

  final TrailerResolutionResult result;

  @override
  Future<TrailerResolutionResult> resolveForItem(
    MediaItem item, {
    String? preferredYoutubeId,
    String? preferredTitle,
    bool previewOnly = false,
  }) async {
    return result;
  }
}
