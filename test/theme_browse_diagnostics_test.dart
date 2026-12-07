import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/home/browse_catalog_screen.dart';
import 'package:prisva_app/features/home/home_screen.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/player/adaptive_player_screen.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';
import 'package:prisva_app/features/sources_settings/settings_subscreens.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

void main() {
  testWidgets(
    'Production default disables mock demo seeds and shows live TMDB setup banner',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureVaultProvider.overrideWithValue(vault),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(useDemoCatalogSeedProvider), isFalse);
      expect(container.read(libraryControllerProvider).entries, isEmpty);
      expect(container.read(libraryControllerProvider).history, isEmpty);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dune: Part Two'), findsNothing);
      expect(find.text('Connect TMDB for Movies & Series'), findsOneWidget);
      expect(find.bySemanticsLabel('Release notifications'), findsOneWidget);
      expect(find.bySemanticsLabel('Switch light or dark theme'), findsNothing);
      expect(find.bySemanticsLabel('Cast or active sources'), findsNothing);

      // Expandable Category Pill opens & collapses cleanly on selection
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Movies'), findsNothing);
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(find.text('Movies'), findsOneWidget);
      await tester.tap(find.text('Movies'));
      await tester.pumpAndSettle();
      expect(find.text('Anime'), findsNothing);
    },
  );

  test(
    'Library, History, and Sources persist to SharedPreferences and delete cleanly',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();

      final container1 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureVaultProvider.overrideWithValue(vault),
        ],
      );
      expect(container1.read(sourcesControllerProvider), isEmpty);
      expect(container1.read(offlineControllerProvider).downloads, isEmpty);

      const sampleItem = MediaItem(
        id: 'tmdb-movie-999',
        tmdbId: 999,
        title: 'Live Persist Test',
        type: MediaType.movie,
        year: 2026,
        rating: 8.5,
        genres: ['Sci-Fi'],
        qualityBadge: '4K',
        accentColors: MediaItem.defaultArtworkColors,
      );

      container1
          .read(libraryControllerProvider.notifier)
          .setStatus(sampleItem, LibraryStatus.watching);
      container1
          .read(libraryControllerProvider.notifier)
          .recordPlayback(
            item: sampleItem,
            episodeLabel: 'Movie',
            position: const Duration(minutes: 12),
            duration: const Duration(minutes: 90),
          );
      final err = await container1
          .read(sourcesControllerProvider.notifier)
          .addValidatedSource(
            name: 'My Real JSON',
            rawUrl: 'https://example.com/manifest.json',
            kind: SourceKind.json,
          );
      expect(err, isNull);
      container1.dispose();

      // Fresh container reads persisted Library, History & Sources cleanly
      final container2 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureVaultProvider.overrideWithValue(vault),
        ],
      );
      addTearDown(container2.dispose);

      final lib2 = container2.read(libraryControllerProvider);
      expect(lib2.entries.length, 1);
      expect(lib2.entries.first.item.title, 'Live Persist Test');
      expect(lib2.history.length, 1);
      expect(lib2.history.first.title, 'Live Persist Test');

      final sources2 = container2.read(sourcesControllerProvider);
      expect(sources2.length, 1);
      expect(sources2.first.name, 'My Real JSON');

      container2
          .read(sourcesControllerProvider.notifier)
          .removeSource(sources2.first.id);
      expect(container2.read(sourcesControllerProvider), isEmpty);
    },
  );

  testWidgets(
    'AdaptivePlayerScreen locks HUD to Dark Cinema glass even under Light app theme',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = MockCatalogRepository();
      final anime = repo.fetchCatalog().last;
      final bundle = repo.fetchDetailBundle(anime);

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
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: AdaptivePlayerScreen(
              request: PlayerLaunchRequest(
                mode: PlayerMode.anime,
                item: anime,
                title: anime.title,
                episodeLabel: 'Ep 1',
                bundle: bundle,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify HUD text ('Episodes') inherits dark-theme bright text inside light MaterialApp.
      final textWidget = tester.widget<Text>(find.text('Episodes'));
      expect(textWidget.style?.color, const Color(0xFFF5F5F7));
    },
  );

  testWidgets(
    'BrowseCatalogScreen sorts and MetadataKeysScreen exposes live API diagnostics',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('browse_scope'),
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
      await tester.tap(find.text('Top Rated'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('metadata_scope'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const MetadataKeysScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Using Demo Data'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Real-Time API Diagnostics'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Real-Time API Diagnostics'), findsOneWidget);
      expect(find.text('Test All APIs'), findsOneWidget);
    },
  );
}
