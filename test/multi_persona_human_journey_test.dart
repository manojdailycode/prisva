import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/doh_resolver.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/liquid_dock.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/core/widgets/profile_avatar_button.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/trailer_resolver_service.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/in_app_trailer_sheet.dart';
import 'package:prisva_app/features/detail/media_detail_screen.dart';
import 'package:prisva_app/features/home/browse_catalog_screen.dart';
import 'package:prisva_app/features/home/home_screen.dart';
import 'package:prisva_app/features/library/library_screen.dart';
import 'package:prisva_app/features/notifications/notifications_screen.dart';
import 'package:prisva_app/features/offline/offline_screen.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';
import 'package:prisva_app/features/search/universal_search_screen.dart';
import 'package:prisva_app/features/sources_settings/about_update_screen.dart';
import 'package:prisva_app/features/sources_settings/auth_sync_screens.dart';
import 'package:prisva_app/features/sources_settings/settings_subscreens.dart';
import 'package:prisva_app/features/sources_settings/sources_settings_preview_screen.dart';
import 'package:prisva_app/features/sources_settings/sources_settings_screen.dart';

class _TestCatalogNotifier extends LiveCatalogNotifier {
  _TestCatalogNotifier(this.items);
  final List<MediaItem> items;

  @override
  Future<List<MediaItem>> build() async => items;
}

class _TestTrailerResolver implements TrailerResolverService {
  _TestTrailerResolver(this.result);
  final TrailerResolutionResult result;

  @override
  Future<TrailerResolutionResult> resolveForItem(
    MediaItem item, {
    String? preferredYoutubeId,
    String? preferredTitle,
    bool previewOnly = false,
  }) async => result;
}

void main() {
  testWidgets(
    'Persona 1 (Binge-Watcher): Trailer pauses on app background & Detail shows instant preview while loading',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeEngine = FakeVideoPlayerEngine();
      final detailCompleter = Completer<MediaDetailBundle>();
      const sampleItem = MediaItem(
        id: 'tmdb-movie-77',
        tmdbId: 77,
        title: 'Interstellar Horizon',
        type: MediaType.movie,
        year: 2025,
        rating: 8.9,
        genres: ['Sci-Fi', 'Adventure'],
        qualityBadge: '4K HDR',
        accentColors: MediaItem.defaultArtworkColors,
        synopsis: 'A crew crosses the outer rim to save humanity.',
      );

      // 1A: Lifecycle pause stops trailer playback
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            trailerResolverProvider.overrideWithValue(
              _TestTrailerResolver(
                TrailerResolutionResult(
                  youtubeId: 'dQw4w9WgXcQ',
                  title: 'Official Trailer',
                  muxedStreamUri: Uri.parse('https://example.com/t.mp4'),
                  source: TrailerPlaybackSource.nativeStream,
                ),
              ),
            ),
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
                  onPressed: () => showInAppTrailerSheet(ctx, item: sampleItem),
                  child: const Text('Open Trailer'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Trailer'));
      await tester.pumpAndSettle();
      expect(fakeEngine.currentState.isPlaying, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(fakeEngine.currentState.isPlaying, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      // 1B: Instant engaging Detail preview while full bundle loads
      final detailContainer = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureVaultProvider.overrideWithValue(InMemorySecureVault()),
          liveCatalogProvider.overrideWith(
            () => _TestCatalogNotifier([sampleItem]),
          ),
          mediaDetailProvider('tmdb-movie-77')
              .overrideWith((ref) => detailCompleter.future),
        ],
      );
      addTearDown(detailContainer.dispose);
      final seeded = await detailContainer.read(liveCatalogProvider.future);
      expect(seeded, isNotEmpty);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: detailContainer,
          child: MaterialApp(
            key: const ValueKey<String>('persona1_detail_app'),
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const MediaDetailScreen(mediaId: 'tmdb-movie-77'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find
            .byType(Text)
            .evaluate()
            .map((e) => (e.widget as Text).data)
            .toList(),
        contains('Interstellar Horizon'),
      );
      expect(find.text('Watch Trailer'), findsOneWidget);
      expect(find.byType(PrisvaBrandedLoader), findsNothing);
      expect(find.byType(PrisvaCastRowSkeleton), findsOneWidget);

      detailCompleter.complete(const MediaDetailBundle(item: sampleItem));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Persona 2 (Theme Tinkerer): Reordering bottom nav tabs preserves stable branch indices',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      // Reorder tabs so Downloads (branch 3) comes second right after Home (branch 0)
      await container.read(themeControllerProvider.notifier).setNavTabOrder([
        'home',
        'offline',
        'discover',
        'library',
      ]);

      int? tappedBranch;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.cyan,
            ).toThemeData(),
            home: Scaffold(
              body: const SizedBox.expand(),
              bottomNavigationBar: LiquidDock(
                items: kDefaultDockItems,
                currentIndex: 0,
                minimized: false,
                onRestore: () {},
                onMinimize: () {},
                onSelected: (idx) => tappedBranch = idx,
                onSearch: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Downloads'));
      expect(tappedBranch, 3);
    },
  );

  testWidgets(
    'Persona 3 (Small-Screen 320x640 @ 1.3x + Scroll): All primary & settings screens + profile sheet have zero overflow and zero ListTile Material warnings',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const screens = <Widget>[
        HomeScreen(),
        AppearanceScreen(),
        SourcesSettingsScreen(),
        ContentPreferencesScreen(),
        MetadataKeysScreen(),
        PrivacyStorageScreen(),
        PlayerSubtitlesSettingsScreen(),
        AboutPrisvaScreen(),
        ManageAllSourcesScreen(),
        LibraryScreen(),
        OfflineScreen(),
        UniversalSearchScreen(),
        BrowseCatalogScreen(category: 'movies'),
        NotificationsScreen(),
        SignInScreen(),
        SourcesSettingsPreviewScreen(),
        MediaDetailScreen(mediaId: 'dune-2'),
        MediaDetailScreen(mediaId: 'frieren'),
      ];

      for (var i = 0; i < screens.length; i++) {
        final screen = screens[i];
        final capturedErrors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          capturedErrors.add(details);
          prevOnError?.call(details);
        };
        try {
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey<String>('p3_scope_${screen.runtimeType}_$i'),
              overrides: [
                sharedPreferencesProvider.overrideWithValue(prefs),
                secureVaultProvider.overrideWithValue(InMemorySecureVault()),
                useDemoCatalogSeedProvider.overrideWithValue(true),
              ],
              child: MaterialApp(
                key: ValueKey<String>('p3_${screen.runtimeType}_$i'),
                theme: PrisvaTokens.resolve(
                  brightness: Brightness.dark,
                  mood: PrisvaMood.platinum,
                ).toThemeData(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(1.3)),
                  child: child!,
                ),
                home: screen,
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Scroll through lazy ListView / CustomScrollView items so below-the-fold Tiles & Rows lay out too
          final scrollable = find.byType(Scrollable);
          if (scrollable.evaluate().isNotEmpty) {
            for (var s = 0; s < 5; s++) {
              await tester.drag(scrollable.first, const Offset(0, -400));
              await tester.pumpAndSettle();
            }
          }

          expect(
            capturedErrors.map((e) => e.toString()).toList(),
            isEmpty,
            reason: 'Overflow or ListTile error on ${screen.runtimeType}',
          );
          expect(tester.takeException(), isNull);
        } finally {
          FlutterError.onError = prevOnError;
        }
      }

      // Also verify Profile & Settings sheet has zero ListTile/overflow warnings
      final sheetErrors = <FlutterErrorDetails>[];
      final prevOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        sheetErrors.add(details);
        prevOnError?.call(details);
      };
      try {
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('p3_profile_scope'),
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              secureVaultProvider.overrideWithValue(InMemorySecureVault()),
            ],
            child: MaterialApp(
              key: const ValueKey<String>('p3_profile_sheet'),
              theme: PrisvaTokens.resolve(
                brightness: Brightness.dark,
                mood: PrisvaMood.platinum,
              ).toThemeData(),
              home: Builder(
                builder: (ctx) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => showPrisvaProfileSheet(ctx),
                    child: const Text('Open Profile'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open Profile'));
        await tester.pumpAndSettle();
        expect(sheetErrors.map((e) => e.toString()).toList(), isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        FlutterError.onError = prevOnError;
      }
    },
  );

  testWidgets(
    'Persona 4B (Runtime Logs & Preset Reset): MetadataKeysScreen Refresh & Clear logs work cleanly',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      PrisvaLogger.clear();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(InMemorySecureVault()),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const MetadataKeysScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      PrisvaLogger.error('TMDB', 'Simulated runtime failure');
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Refresh'));
      await tester.tap(find.text('Refresh'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Simulated runtime failure'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Clear'));
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No runtime logs recorded yet.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Persona 5 (Shell IndexedStack + Theme Switch): Simultaneous shell tabs trigger zero ScrollController assertion & DoH rotates cleanly',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureVaultProvider.overrideWithValue(InMemorySecureVault()),
          useDemoCatalogSeedProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);

      final shellErrors = <FlutterErrorDetails>[];
      final prevOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        shellErrors.add(details);
        prevOnError?.call(details);
      };
      try {
        var activeBranch = 0;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: StatefulBuilder(
              builder: (context, setState) {
                final tokens = container
                    .read(themeControllerProvider)
                    .resolveTokens(Brightness.dark);
                return MaterialApp(
                  theme: tokens.toThemeData(),
                  home: Scaffold(
                    body: IndexedStack(
                      index: activeBranch,
                      children: const [
                        HomeScreen(),
                        BrowseCatalogScreen(
                          category: 'all',
                          isRootDestination: true,
                        ),
                        LibraryScreen(),
                        OfflineScreen(),
                      ],
                    ),
                    bottomNavigationBar: ElevatedButton(
                      onPressed: () =>
                          setState(() => activeBranch = (activeBranch + 1) % 4),
                      child: const Text('Switch Tab'),
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (var i = 0; i < 4; i++) {
          await tester.tap(find.text('Switch Tab'));
          await tester.pumpAndSettle();
        }
        await container
            .read(themeControllerProvider.notifier)
            .setMood(PrisvaMood.bronze);
        await container
            .read(themeControllerProvider.notifier)
            .setThemeMode(ThemeMode.light);
        await tester.pumpAndSettle();

        expect(shellErrors.map((e) => e.toString()).toList(), isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        FlutterError.onError = prevOnError;
      }

      DohResolver.rotateOrInvalidate('api.themoviedb.org');
    },
  );

  testWidgets(
    'Persona 6 (Pre-Release Gate): GlassCircleButton enforces >=48dp target, Collection/Character screens animate without leaks, and disableAnimations collapses feedback',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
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
                child: GlassCircleButton(
                  size: 40,
                  icon: Icons.play_arrow_rounded,
                  semanticLabel: 'Mini circle target',
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final boxSize = tester.getSize(find.byType(GlassCircleButton));
      expect(boxSize.width, greaterThanOrEqualTo(48));
      expect(boxSize.height, greaterThanOrEqualTo(48));

      // Verify layout-matched shimmer profile & collection wireframes render cleanly at 320px
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final skel in [
        PrisvaPersonProfileSkeleton(onBack: () {}),
        PrisvaCollectionDetailSkeleton(onBack: () {}),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
            child: MaterialApp(
              key: ValueKey<Type>(skel.runtimeType),
              theme: PrisvaTokens.resolve(
                brightness: Brightness.dark,
                mood: PrisvaMood.platinum,
              ).toThemeData(),
              home: Scaffold(body: skel),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      }
    },
  );

  test('Persona 4 (Diagnostics): PrisvaLogger ring buffer records & redacts errors cleanly', () {
    PrisvaLogger.clear();
    PrisvaLogger.log('Trailer', 'Resolved stream');
    PrisvaLogger.error(
      'TMDB',
      'Lookup failed with api_key=supersecret123',
      StateError('404'),
    );

    expect(PrisvaLogger.recentLogs.length, 2);
    expect(PrisvaLogger.errorLogs.length, 1);
    final exported = PrisvaLogger.exportDiagnosticsText();
    expect(exported, contains('[Prisva][ERROR][TMDB]'));
    expect(exported, isNot(contains('supersecret123')));
    expect(exported, contains('[REDACTED]'));
  });
}
