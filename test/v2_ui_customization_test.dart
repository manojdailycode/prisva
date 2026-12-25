import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/glass_surface.dart';
import 'package:prisva_app/core/widgets/liquid_dock.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/home/browse_catalog_screen.dart';
import 'package:prisva_app/features/home/home_screen.dart';
import 'package:prisva_app/features/home/widgets/featured_hero_carousel.dart';
import 'package:prisva_app/features/sources_settings/settings_subscreens.dart';

void main() {
  testWidgets(
    'FeaturedHeroCarousel relocates category bar cleanly, removes side arrows, supports swipe drag + auto-advance, and renders Play Trailer',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      MediaType selected = MediaType.all;

      final slides = [
        MediaItem(
          id: 'tmdb-movie-1',
          title: 'Dune: Part Two',
          type: MediaType.movie,
          year: 2024,
          rating: 8.8,
          genres: const ['Sci-Fi'],
          qualityBadge: '4K HDR',
          accentColors: MediaItem.defaultArtworkColors,
        ),
        MediaItem(
          id: 'al-21',
          title: 'Frieren',
          type: MediaType.anime,
          year: 2024,
          rating: 9.1,
          genres: const ['Fantasy'],
          qualityBadge: 'SUB',
          accentColors: MediaItem.defaultArtworkColors,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Scaffold(
              body: FeaturedHeroCarousel(
                slides: slides,
                heroHeight: 480,
                selectedMode: selected,
                hasUnread: true,
                onSelectCategory: (m) => selected = m,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Side arrow overlay icons are removed; swipe gesture drives slides cleanly
      expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
      expect(find.bySemanticsLabel('Watch trailer'), findsOneWidget);
      expect(find.text('Trailer'), findsOneWidget);
      expect(find.text('Dune: Part Two'), findsOneWidget);

      await tester.drag(find.byType(PageView), const Offset(-420, 0));
      await tester.pumpAndSettle();
      expect(find.text('Frieren'), findsOneWidget);

      await tester.drag(find.byType(PageView), const Offset(420, 0));
      await tester.pumpAndSettle();
      expect(find.text('Dune: Part Two'), findsOneWidget);

      // Auto-advance moves to next slide after idle cooldown (10s post-manual)
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('Frieren'), findsOneWidget);

      await tester.tap(find.text('Anime'));
      expect(selected, MediaType.anime);
    },
  );

  testWidgets(
    'LiquidDock renders all 5 bottom nav styles, search-in-bar, icons-only, and hidden tabs cleanly',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      for (final style in PrisvaBottomNavStyle.values) {
        await container
            .read(themeControllerProvider.notifier)
            .setBottomNavStyle(style);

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
                  onSelected: (_) {},
                  onSearch: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Home'), findsWidgets);
      }

      await container
          .read(themeControllerProvider.notifier)
          .setBottomNavStyle(PrisvaBottomNavStyle.classicDocked);
      await container
          .read(themeControllerProvider.notifier)
          .setNavSearchPlacement(PrisvaNavSearchPlacement.inNavBar);
      await container
          .read(themeControllerProvider.notifier)
          .toggleNavTabVisibility('offline');
      await tester.pumpAndSettle();

      expect(find.text('Search'), findsOneWidget);
      expect(find.text('Downloads'), findsNothing);
    },
  );

  test('ThemeController supports custom colors, OLED black, presets, and JSON export/import', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(themeControllerProvider.notifier);
    await ctrl.setCustomColors(
      accent: const Color(0xFFFF6B00),
      canvas: const Color(0xFF000000),
    );
    await ctrl.setOledTrueBlack(true);
    await ctrl.saveCurrentThemeAs('Amber OLED');

    final jsonStr = ctrl.exportCurrentThemeJson();
    await ctrl.applyStudioPreset('apple_editorial');
    expect(
      container.read(themeControllerProvider).designStyle,
      PrisvaDesignStyle.editorialMinimal,
    );

    final ok = await ctrl.importThemeJson(jsonStr);
    expect(ok, isTrue);
    expect(container.read(themeControllerProvider).oledTrueBlack, isTrue);
    expect(container.read(themeControllerProvider).useCustomColor, isTrue);
  });

  testWidgets(
    'PosterCard hides unrated 0.0 and Top10RankedCard + SpotlightWideCard render cleanly',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const unrated = MediaItem(
        id: 'tmdb-movie-500',
        title: 'Fresh Premiere',
        type: MediaType.movie,
        year: 2026,
        rating: 0.0,
        genres: ['Drama'],
        qualityBadge: '4K',
        accentColors: MediaItem.defaultArtworkColors,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    SizedBox(
                      width: 140,
                      child: PosterCard(item: unrated, onTap: () {}),
                    ),
                    SizedBox(
                      width: 154,
                      child: Top10RankedCard(
                        item: unrated,
                        rank: 1,
                        onTap: () {},
                      ),
                    ),
                    SpotlightWideCard(
                      item: unrated,
                      width: 260,
                      onTap: () {},
                      onTrailerTap: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('0.0'), findsNothing);
      expect(find.text('1'), findsWidgets);
      expect(find.text('Trailer'), findsOneWidget);
    },
  );

  testWidgets(
    'Discover hides header search icon when navSearchPlacement is detachedCircle and shows it in inNavBar/topHeader',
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
            home: const BrowseCatalogScreen(
              category: 'discover',
              isRootDestination: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default detachedCircle hides header search to avoid duplicating the bottom orb.
      expect(find.bySemanticsLabel('Search in category'), findsNothing);
      expect(find.bySemanticsLabel('Release notifications'), findsOneWidget);

      final ctx = tester.element(find.byType(BrowseCatalogScreen));
      final container = ProviderScope.containerOf(ctx);
      await container
          .read(themeControllerProvider.notifier)
          .setNavSearchPlacement(PrisvaNavSearchPlacement.inNavBar);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Search in category'), findsOneWidget);

      await container
          .read(themeControllerProvider.notifier)
          .setNavSearchPlacement(PrisvaNavSearchPlacement.topHeader);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Search in category'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'AppearanceScreen Save Theme & Import JSON dialogs close without TextEditingController or Overlay GlobalKey errors',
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
            home: const AppearanceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Universal Color Studio'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Universal Color Studio'));
      await tester.tap(find.text('Universal Color Studio'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Save Theme'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Save Theme'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Theme'));
      await tester.pumpAndSettle();

      expect(find.text('Save Theme Preset'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Cinema Amber');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Cinema Amber'), findsOneWidget);

      await tester.ensureVisible(find.text('Import'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      expect(find.text('Import Theme JSON'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'LiquidDock fills full bar width (no shrinking) and switches tabs smoothly on horizontal drag',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final selectedIndices = <int>[];
      var currentIdx = 0;

      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: const SizedBox.expand(),
                bottomNavigationBar: LiquidDock(
                  items: kDefaultDockItems,
                  currentIndex: currentIdx,
                  minimized: false,
                  onRestore: () {},
                  onMinimize: () {},
                  onSelected: (idx) {
                    selectedIndices.add(idx);
                    setState(() => currentIdx = idx);
                  },
                  onSearch: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify full-width pill (412 - 28 outer padding - 66 search area = 318px), not shrunk!
      final homeRect = tester.getRect(find.text('Home').first);
      final downloadsRect = tester.getRect(find.text('Downloads'));
      expect(downloadsRect.right - homeRect.left, greaterThan(230));

      // Drag from Home icon horizontally across Discover -> Library.
      await tester.dragFrom(homeRect.center, const Offset(165, 0));
      await tester.pumpAndSettle();

      expect(selectedIndices, isNotEmpty);
      expect(currentIdx, greaterThanOrEqualTo(2));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Top Notification and Profile buttons use crystal clear GlassStyle with transparent fill and dark icon in Light Mode',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Scaffold(
              body: Row(
                children: [
                  GlassCircleButton(
                    size: 44,
                    icon: Icons.notifications_outlined,
                    semanticLabel: 'Release notifications',
                    crystalClear: true,
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final btn = tester.widget<GlassCircleButton>(
        find.byType(GlassCircleButton),
      );
      expect(btn.crystalClear, isTrue);

      final glass = tester.widget<GlassSurface>(find.byType(GlassSurface));
      expect(glass.style, GlassStyle.crystal);

      final icon = tester.widget<Icon>(
        find.byIcon(Icons.notifications_outlined),
      );
      expect(
        icon.color,
        PrisvaTokens.resolve(
          brightness: Brightness.light,
          mood: PrisvaMood.platinum,
        ).textPrimary,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'PrisvaGlassActionCluster groups Notification and Profile in unified crystal GlassStyle pill',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Scaffold(
              body: PrisvaGlassActionCluster(
                showUnreadDot: true,
                onNotificationsTap: () {},
                onProfileTap: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final glass = tester.widget<GlassSurface>(find.byType(GlassSurface));
      expect(glass.style, GlassStyle.crystal);
      expect(find.bySemanticsLabel('Release notifications'), findsOneWidget);
      expect(find.bySemanticsLabel('Profile and settings'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Switching mood, heroStyle, and categoryBarPosition never attaches ScrollController twice',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final slides = [
        MediaItem(
          id: 'tmdb-movie-1',
          title: 'Dune: Part Two',
          type: MediaType.movie,
          year: 2024,
          rating: 8.8,
          genres: const ['Sci-Fi'],
          qualityBadge: '4K',
          accentColors: MediaItem.defaultArtworkColors,
        ),
        MediaItem(
          id: 'al-21',
          title: 'Frieren',
          type: MediaType.anime,
          year: 2024,
          rating: 9.1,
          genres: const ['Fantasy'],
          qualityBadge: 'SUB',
          accentColors: MediaItem.defaultArtworkColors,
        ),
      ];

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Scaffold(
              body: FeaturedHeroCarousel(
                slides: slides,
                heroHeight: 460,
                selectedMode: MediaType.all,
                hasUnread: false,
                onSelectCategory: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final themeCtrl = container.read(themeControllerProvider.notifier);
      await themeCtrl.setMood(PrisvaMood.cyan);
      await themeCtrl.setHeroStyle(PrisvaHeroStyle.framedCarousel);
      await tester.pumpAndSettle();

      await themeCtrl.setCategoryBarPosition(
        PrisvaCategoryBarPosition.belowHero,
      );
      await tester.pump();
      await themeCtrl.setMood(PrisvaMood.bronze);
      await themeCtrl.setHeroStyle(PrisvaHeroStyle.fullBleed);
      await tester.pumpAndSettle();

      await tester.drag(find.byType(PageView), const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.cyan,
            ).toThemeData(),
            home: const AppearanceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Expand All'));
      await tester.pumpAndSettle();
      await themeCtrl.setMood(PrisvaMood.cyan);
      await tester.drag(find.byType(ListView).first, const Offset(0, -320));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'HomeScreen fixes Prisva brand in hero top-left (scrolls away) and keeps only Notification+Profile pinned top-right',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            useDemoCatalogSeedProvider.overrideWithValue(true),
          ],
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

      expect(find.text('Prisva'), findsOneWidget);
      expect(find.bySemanticsLabel('Release notifications'), findsOneWidget);
      expect(find.bySemanticsLabel('Profile and settings'), findsOneWidget);

      await tester.drag(
        find.byKey(const PageStorageKey<String>('prisva_home_scroll')),
        const Offset(0, -650),
      );
      await tester.pumpAndSettle();

      expect(find.text('Prisva'), findsNothing);
      expect(find.bySemanticsLabel('Release notifications'), findsOneWidget);
      expect(find.bySemanticsLabel('Profile and settings'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
