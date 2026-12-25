import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/notifications/release_alerts_sign_in_sheet.dart';
import 'package:prisva_app/features/offline/offline_screen.dart';
import 'package:prisva_app/features/sources_settings/settings_subscreens.dart';
import 'package:prisva_app/main.dart';

class _FakePermissionGateway implements PermissionGateway {
  _FakePermissionGateway({
    this.initialMedia = PrisvaPermissionAccess.denied,
    this.initialNotifications = PrisvaPermissionAccess.denied,
    this.requestResult,
  });

  PrisvaPermissionAccess initialMedia;
  PrisvaPermissionAccess initialNotifications;
  PrisvaPermissionAccess? requestResult;

  final List<PrisvaPermissionScope> checked = [];
  final List<PrisvaPermissionScope> requested = [];
  int openSettingsCount = 0;

  @override
  Future<PrisvaPermissionAccess> check(PrisvaPermissionScope scope) async {
    checked.add(scope);
    return switch (scope) {
      PrisvaPermissionScope.mediaStorage => initialMedia,
      PrisvaPermissionScope.notifications => initialNotifications,
    };
  }

  @override
  Future<PrisvaPermissionAccess> request(PrisvaPermissionScope scope) async {
    requested.add(scope);
    final outcome = requestResult ?? PrisvaPermissionAccess.granted;
    switch (scope) {
      case PrisvaPermissionScope.mediaStorage:
        initialMedia = outcome;
      case PrisvaPermissionScope.notifications:
        initialNotifications = outcome;
    }
    return outcome;
  }

  @override
  Future<bool> openSettings() async {
    openSettingsCount += 1;
    return true;
  }
}

void main() {
  testWidgets(
    'Cold launch & Welcome screen never request permissions prematurely',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final gateway = _FakePermissionGateway();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            permissionGatewayProvider.overrideWithValue(gateway),
            useDemoCatalogSeedProvider.overrideWithValue(true),
          ],
          child: const PrisvaApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();

      expect(find.text('Welcome to Prisva'), findsOneWidget);
      expect(gateway.requested, isEmpty);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(gateway.requested, isEmpty);
    },
  );

  testWidgets(
    'Offline Device Files asks first-time Media permission just-in-time before FilePicker',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final gateway = _FakePermissionGateway(
        initialMedia: PrisvaPermissionAccess.denied,
        requestResult: PrisvaPermissionAccess.granted,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            permissionGatewayProvider.overrideWithValue(gateway),
            useDemoCatalogSeedProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const OfflineScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Device Files'));
      await tester.pumpAndSettle();
      expect(gateway.requested, isEmpty);

      await tester.tap(find.text('+ Open Video File (.mkv / .mp4)'));
      await tester.pumpAndSettle();

      expect(find.text('FIRST-TIME PERMISSION'), findsOneWidget);
      expect(find.text('Access Your Device Videos'), findsOneWidget);
      expect(gateway.requested, isEmpty);

      await tester.tap(find.text('Allow Video Access'));
      await tester.pumpAndSettle();

      expect(gateway.requested, [PrisvaPermissionScope.mediaStorage]);
      expect(prefs.getBool('prisva_perm_asked_media_storage'), isTrue);
    },
  );

  testWidgets(
    'Notification prompt asks first-time on reminder, respects Not Now, and handles permanently denied',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final gateway = _FakePermissionGateway(
        initialNotifications: PrisvaPermissionAccess.denied,
      );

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
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            permissionGatewayProvider.overrideWithValue(gateway),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.bronze,
            ).toThemeData(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        showReleaseAlertsSignInSheet(context, item: upcoming),
                    child: const Text('Notify'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Notify'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remind on this device only (No Cloud Sync)'));
      await tester.pumpAndSettle();

      expect(find.text('Stay Updated on Releases'), findsOneWidget);
      expect(gateway.requested, isEmpty);

      // Dismissing optional permission records preference and avoids nagging
      await tester.tap(find.text('Not Now'));
      await tester.pumpAndSettle();
      expect(gateway.requested, isEmpty);
      expect(prefs.getBool('prisva_perm_declined_notifications'), isTrue);

      // Second attempt does not nag again
      await tester.tap(find.text('Notify'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remind on this device only (No Cloud Sync)'));
      await tester.pumpAndSettle();
      expect(find.text('Stay Updated on Releases'), findsNothing);

      // Permanently denied Media opens System Settings sheet
      gateway.initialMedia = PrisvaPermissionAccess.permanentlyDenied;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            permissionGatewayProvider.overrideWithValue(gateway),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const PrivacyStorageScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('APP PERMISSIONS (JUST-IN-TIME)'), findsOneWidget);
      expect(find.text('Off in Settings'), findsOneWidget);

      await tester.tap(find.text('Device Videos & Files'));
      await tester.pumpAndSettle();
      expect(find.text('Open System Settings'), findsOneWidget);

      await tester.tap(find.text('Open System Settings'));
      await tester.pumpAndSettle();
      expect(gateway.openSettingsCount, 1);
    },
  );

  testWidgets(
    'iPhone Appearance Studio renders live preview, display segment, and mood cards cleanly',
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

      expect(find.text('IPHONE LIQUID GLASS'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Curated Cinema Moods'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Curated Cinema Moods'));
      await tester.pumpAndSettle();
      expect(find.text('Curated Cinema Moods'), findsOneWidget);
      await tester.tap(find.text('Curated Cinema Moods'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Champagne Bronze'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Champagne Bronze'));
      await tester.pumpAndSettle();
      expect(find.text('Champagne Bronze'), findsOneWidget);

      await tester.tap(find.text('Champagne Bronze'));
      await tester.pumpAndSettle();
      expect(prefs.getString('prisva_theme_mood'), PrisvaMood.bronze.name);

      await tester.scrollUntilVisible(
        find.text('Bottom Dock Customizer'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Bottom Dock Customizer'));
      await tester.pumpAndSettle();
      expect(find.text('Bottom Dock Customizer'), findsOneWidget);
      await tester.tap(find.text('Bottom Dock Customizer'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Docked Bar'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Docked Bar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Docked Bar'));
      await tester.pumpAndSettle();
      expect(
        prefs.getString('prisva_bottom_nav_style'),
        PrisvaBottomNavStyle.classicDocked.name,
      );
    },
  );
}
