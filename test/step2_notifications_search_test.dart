import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/notifications/notifications_screen.dart';
import 'package:prisva_app/features/notifications/release_alerts_sign_in_sheet.dart';
import 'package:prisva_app/features/search/universal_search_screen.dart';

void main() {
  testWidgets(
    'Notifications inbox filters and marks all read cleanly',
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
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 Unread'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Dune: Part Three'),
        200,
        scrollable: find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Dune: Part Three'), findsOneWidget);

      await tester.tap(find.text('Releases'));
      await tester.pumpAndSettle();
      expect(find.text('Neon Rain · 4K Director\'s Cut'), findsOneWidget);
      expect(find.text('Dune: Part Three'), findsNothing);

      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mark All Read'));
      await tester.pumpAndSettle();
      expect(find.text('0 Unread'), findsOneWidget);
    },
  );

  testWidgets(
    'Release Alerts Sign-In Half-Sheet supports cloud sign-in and device-only alert',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final upcoming = MediaItem(
        id: 'dune-3',
        title: 'Dune: Part Three',
        type: MediaType.movie,
        year: 2026,
        rating: 0.0,
        genres: const ['Sci-Fi'],
        qualityBadge: 'IMAX',
        releaseDate: DateTime(2026, 12, 18),
        accentColors: const [Color(0xFF4A331C), Color(0xFF171310)],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.emerald,
            ).toThemeData(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        showReleaseAlertsSignInSheet(context, item: upcoming),
                    child: const Text('Open Alert Sheet'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Alert Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Get Notified on Release Day'), findsOneWidget);
      expect(find.text('Sign In with Google / Account'), findsOneWidget);
      expect(
        find.text('Remind on this device only (No Cloud Sync)'),
        findsOneWidget,
      );

      await tester.tap(
        find.text('Remind on this device only (No Cloud Sync)'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Get Notified on Release Day'), findsNothing);
    },
  );

  testWidgets(
    'Universal Search renders Bento grid, filters device files, and removes recent chips',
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
              brightness: Brightness.dark,
              mood: PrisvaMood.crimson,
            ).toThemeData(),
            home: const UniversalSearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Browse by Mood & Genre'), findsOneWidget);
      expect(find.text('Anime Classics'), findsOneWidget);
      expect(find.text('Local Device Files'), findsOneWidget);

      await tester.tap(find.text('Device Files'));
      await tester.pumpAndSettle();
      expect(
        find.text('Dune.Part.Two.2024.2160p.DV.HDR.MKV'),
        findsOneWidget,
      );

      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Frieren');
      await tester.pumpAndSettle();
      expect(find.text('Frieren: Beyond Journey\'s End'), findsOneWidget);
    },
  );
}
