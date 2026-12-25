import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/liquid_dock.dart';
import 'package:prisva_app/core/widgets/profile_avatar_button.dart';
import 'package:prisva_app/features/sources_settings/settings_subscreens.dart';

void main() {
  testWidgets(
    'kDefaultDockItems uses crisp Apple Cupertino glyphs matching OTT nav standards',
    (tester) async {
      expect(kDefaultDockItems.length, 4);
      expect(kDefaultDockItems[0].icon, CupertinoIcons.house);
      expect(kDefaultDockItems[0].selectedIcon, CupertinoIcons.house_fill);
      expect(kDefaultDockItems[1].icon, CupertinoIcons.compass);
      expect(kDefaultDockItems[2].icon, CupertinoIcons.square_stack_3d_up);
      expect(kDefaultDockItems[3].icon, CupertinoIcons.arrow_down_circle);
    },
  );

  testWidgets(
    'AppearanceScreen starts with minimal accordion disclosure and expands on Expand All',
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

      // Default minimal state: deep mood grid stays tucked inside accordion
      expect(find.text('Champagne Bronze'), findsNothing);
      expect(find.text('Expand All'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Curated Cinema Moods'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Curated Cinema Moods'), findsOneWidget);
      expect(find.text('Champagne Bronze'), findsNothing);

      await tester.tap(find.text('Expand All'));
      await tester.pumpAndSettle();

      expect(find.text('Minimal'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Champagne Bronze'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Champagne Bronze'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'showPrisvaProfileSheet renders Account card, Quick Studio pills, and grouped rows at 320px @ 1.3x',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.cobalt,
            ).toThemeData(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: ElevatedButton(
                    onPressed: () => showPrisvaProfileSheet(ctx),
                    child: const Text('Open Profile'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Profile'));
      await tester.pumpAndSettle();

      expect(find.text('Profile & Quick Studio'), findsOneWidget);
      expect(find.text('Sign in & Cloud Sync'), findsOneWidget);
      expect(find.text('Instant Look & Glass'), findsOneWidget);
      expect(find.text('CUSTOMIZATION & CONTENT'), findsOneWidget);

      // Tap Dark mode pill inside Profile sheet
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(prefs.getString('prisva_theme_mode'), 'dark');

      await tester.scrollUntilVisible(
        find.text('SOURCES & SYSTEM'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('SOURCES & SYSTEM'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'GlassContainer disables BackdropFilter inside inline scroll cards and PrisvaGlassActionCluster uses Cupertino symbols',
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
              body: Column(
                children: [
                  const GlassContainer(child: Text('Inline Card')),
                  PrisvaGlassActionCluster(
                    onSearchTap: () {},
                    onNotificationsTap: () {},
                    onProfileTap: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(CupertinoIcons.search), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.bell), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.person), findsOneWidget);
      // Only PrisvaGlassActionCluster mounts BackdropFilter; inline GlassContainer skips it
      expect(find.byType(BackdropFilter), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'GlassPillButton protects against duplicate taps when loading or disabled and honors reduced motion',
    (tester) async {
      var taps = 0;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.cobalt,
            ).toThemeData(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: Scaffold(
              body: Column(
                children: [
                  GlassPillButton(
                    label: 'Disabled',
                    enabled: false,
                    isPrimary: true,
                    onTap: () => taps++,
                  ),
                  GlassPillButton(
                    label: 'Submitting',
                    isLoading: true,
                    isPrimary: true,
                    onTap: () => taps++,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Disabled'));
      await tester.tap(find.text('Submitting'));
      await tester.pump();

      expect(taps, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
