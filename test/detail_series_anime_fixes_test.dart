import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/media_detail_screen.dart';
import 'package:prisva_app/features/player/adaptive_player_screen.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';

void main() {
  Widget wrapScreen({
    required SharedPreferences prefs,
    required String mediaId,
    required MediaDetailBundle bundle,
  }) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        mediaDetailProvider(mediaId).overrideWith((_) async => bundle),
        videoPlayerEngineFactoryProvider.overrideWithValue(
          () => FakeVideoPlayerEngine(initialPlaying: false),
        ),
      ],
      child: MaterialApp(
        theme: PrisvaTokens.resolve(
          brightness: Brightness.light,
          mood: PrisvaMood.platinum,
        ).toThemeData(),
        home: MediaDetailScreen(mediaId: mediaId),
      ),
    );
  }

  testWidgets('TV Series sort button toggles ascending and descending order', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    const bundle = MediaDetailBundle(
      item: MediaItem(
        id: 'tv-2099',
        title: 'Blade Runner 2099',
        type: MediaType.series,
        year: 2026,
        rating: 8.6,
        genres: ['Sci-Fi'],
        qualityBadge: '4K',
        accentColors: MediaItem.defaultArtworkColors,
      ),
      seasons: [1],
      episodes: [
        EpisodeItem(
          id: 'ep-1',
          seasonNumber: 1,
          episodeNumber: 1,
          title: 'Hades',
          summary: 'First episode.',
          runtimeMinutes: 63,
        ),
        EpisodeItem(
          id: 'ep-2',
          seasonNumber: 1,
          episodeNumber: 2,
          title: 'Birther of Worlds',
          summary: 'Second episode.',
          runtimeMinutes: 62,
        ),
        EpisodeItem(
          id: 'ep-3',
          seasonNumber: 1,
          episodeNumber: 3,
          title: 'Ho, Ho, Folks',
          summary: 'Third episode.',
          runtimeMinutes: 56,
        ),
      ],
    );

    await tester.pumpWidget(
      wrapScreen(prefs: prefs, mediaId: 'tv-2099', bundle: bundle),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
    await tester.pumpAndSettle();

    final e1BeforeY = tester.getTopLeft(find.text('E01 · Hades')).dy;
    final e3BeforeY = tester.getTopLeft(find.text('E03 · Ho, Ho, Folks')).dy;
    expect(e1BeforeY, lessThan(e3BeforeY));

    // Toggle sort to descending.
    final sortBtn = find.byWidgetPredicate(
      (w) => w is GlassCircleButton && w.semanticLabel == 'Sort episodes',
    );
    await tester.tap(sortBtn);
    await tester.pumpAndSettle();

    final e1AfterDescY = tester.getTopLeft(find.text('E01 · Hades')).dy;
    final e3AfterDescY = tester.getTopLeft(find.text('E03 · Ho, Ho, Folks')).dy;
    expect(e3AfterDescY, lessThan(e1AfterDescY));

    // Toggle back to ascending.
    await tester.tap(sortBtn);
    await tester.pumpAndSettle();

    final e1AfterAscY = tester.getTopLeft(find.text('E01 · Hades')).dy;
    final e3AfterAscY = tester.getTopLeft(find.text('E03 · Ho, Ho, Folks')).dy;
    expect(e1AfterAscY, lessThan(e3AfterAscY));

    // More menu opens with trailer, stream source, library status, and mark completed.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 350));
    await tester.pumpAndSettle();
    final moreBtn = find.byWidgetPredicate(
      (w) => w is GlassCircleButton && w.semanticLabel == 'More options',
    );
    await tester.tap(moreBtn);
    await tester.pumpAndSettle();
    expect(find.text('Watch Official Trailer'), findsOneWidget);
    expect(find.text('Change Library Status'), findsOneWidget);
    expect(find.text('Mark Completed'), findsOneWidget);
  });

  testWidgets(
    'Anime toolbar aligns layout toggle flush right and Grid long-press opens action sheet while tap plays directly',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      const bundle = MediaDetailBundle(
        item: MediaItem(
          id: 'al-black-clover-2',
          title: 'Black Clover Season 2',
          type: MediaType.anime,
          year: 2026,
          rating: 8.8,
          genres: ['Action', 'Fantasy'],
          qualityBadge: 'SUB · DUB',
          accentColors: MediaItem.defaultArtworkColors,
        ),
        episodes: [
          EpisodeItem(
            id: 'bc-1',
            seasonNumber: 1,
            episodeNumber: 1,
            title: 'Spade Raid',
            summary: 'Episode 1',
            runtimeMinutes: 24,
          ),
          EpisodeItem(
            id: 'bc-2',
            seasonNumber: 1,
            episodeNumber: 2,
            title: 'Devil Union',
            summary: 'Episode 2',
            runtimeMinutes: 24,
          ),
        ],
        streams: [
          StreamCandidate(
            id: 'test-stream',
            sourceName: 'Test source',
            label: 'Episode stream',
            url: 'https://media.example.com/episode.mp4',
            quality: '1080p',
            format: 'MP4',
            latencyMs: 1,
          ),
        ],
      );

      await tester.pumpWidget(
        wrapScreen(prefs: prefs, mediaId: 'al-black-clover-2', bundle: bundle),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
      await tester.pumpAndSettle();

      // Verify layout toggle sits flush right aligned with the Episode card right edge.
      final toggleFinder = find.byWidgetPredicate(
        (w) => w is GlassCircleButton && w.semanticLabel == 'Toggle layout',
      );
      final epCardRightX = tester.getTopRight(find.text('E01 · Spade Raid')).dx;
      final toggleRightX = tester.getTopRight(toggleFinder).dx;
      // Card has download button on its right edge; toggle should be at screen gutter (right of Hide Filler).
      final hideFillerRightX = tester.getTopRight(find.text('Hide Filler')).dx;
      expect(toggleRightX, greaterThan(epCardRightX));
      expect(toggleRightX, greaterThan(hideFillerRightX));

      // Switch to Grid view.
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Spade Raid'));
      await tester.pumpAndSettle();

      // No download buttons are displayed inside the GridView cards.
      expect(
        find.descendant(
          of: find.byType(GridView),
          matching: find.byIcon(Icons.download_outlined),
        ),
        findsNothing,
      );

      // Long-press on Grid card E01 opens the Episode Actions sheet.
      await tester.longPress(find.text('Spade Raid'));
      await tester.pumpAndSettle();

      expect(find.text('Play Episode'), findsOneWidget);
      expect(find.text('Download Episode'), findsOneWidget);
      expect(find.text('Switch Stream Source'), findsOneWidget);
      expect(find.text('Mark Episode Watched'), findsOneWidget);

      // Dismiss sheet, then direct tap plays directly.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Spade Raid'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AdaptivePlayerScreen), findsOneWidget);
    },
  );

  testWidgets(
    'Anime Watch Order sorts Main and Sequels ahead of Side Story and supports filter pills',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      const bundle = MediaDetailBundle(
        item: MediaItem(
          id: 'al-21',
          title: 'One Piece',
          type: MediaType.anime,
          year: 1999,
          rating: 8.8,
          genres: ['Action', 'Adventure'],
          qualityBadge: 'SUB · DUB',
          accentColors: MediaItem.defaultArtworkColors,
        ),
        episodes: [
          EpisodeItem(
            id: 'op-1',
            seasonNumber: 1,
            episodeNumber: 1,
            title: "I'm Luffy!",
            summary: 'Episode 1',
            runtimeMinutes: 24,
          ),
        ],
        watchOrder: [
          WatchOrderNode(
            mediaId: 'al-459',
            relationType: 'SIDE_STORY',
            title: 'One Piece Special 1998',
            year: 1998,
            type: MediaType.anime,
            formatLabel: 'SPECIAL',
          ),
          WatchOrderNode(
            mediaId: 'al-film-red',
            relationType: 'SIDE_STORY',
            title: 'One Piece Film: Red',
            year: 2022,
            type: MediaType.anime,
            formatLabel: 'MOVIE',
          ),
          WatchOrderNode(
            mediaId: 'al-21',
            relationType: 'MAIN',
            title: 'One Piece',
            year: 1999,
            type: MediaType.anime,
            formatLabel: 'TV',
            episodeCount: 1180,
            isCurrent: true,
          ),
          WatchOrderNode(
            mediaId: 'al-99999',
            relationType: 'SEQUEL',
            title: 'The One Piece Remake',
            year: 2026,
            type: MediaType.anime,
            formatLabel: 'TV',
          ),
        ],
      );

      await tester.pumpWidget(
        wrapScreen(prefs: prefs, mediaId: 'al-21', bundle: bundle),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Watch Order'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -450));
      await tester.pumpAndSettle();

      // MAIN appears before SIDE STORY in sorted watch order.
      final mainY = tester.getTopLeft(find.text('MAIN')).dy;
      final filmY = tester.getTopLeft(find.text('One Piece Film: Red')).dy;
      final specialY = tester
          .getTopLeft(find.text('One Piece Special 1998'))
          .dy;
      expect(mainY, lessThan(filmY));
      expect(filmY, lessThan(specialY));

      // Filter pills partition Main & Seasons vs Movies & OVA.
      expect(find.text('All (4)'), findsOneWidget);
      expect(find.text('Main & Seasons (2)'), findsOneWidget);
      expect(find.text('Movies & OVA (2)'), findsOneWidget);

      await tester.ensureVisible(find.text('Movies & OVA (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Movies & OVA (2)'));
      await tester.pumpAndSettle();
      expect(find.text('One Piece Film: Red'), findsOneWidget);
      expect(find.text('The One Piece Remake'), findsNothing);
    },
  );
}
