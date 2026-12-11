import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/features/detail/media_detail_screen.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/library/library_screen.dart';
import 'package:prisva_app/features/offline/offline_screen.dart';
import 'package:prisva_app/features/player/adaptive_player_screen.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';
import 'package:prisva_app/features/sources_settings/settings_subscreens.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

void main() {
  test(
    'Security Guard blocks SSRF, XSS, invalid keys, and redacts secrets',
    () {
      expect(
        PrisvaSecurityGuard.validateExternalUrl('http://127.0.0.1:8080'),
        isNull,
      );
      expect(
        PrisvaSecurityGuard.validateExternalUrl(
          'http://169.254.169.254/latest',
        ),
        isNull,
      );
      expect(
        PrisvaSecurityGuard.validateExternalUrl('javascript:alert(1)'),
        isNull,
      );
      expect(
        PrisvaSecurityGuard.validateExternalUrl(
          'https://my-worker.workers.dev',
        ),
        isNotNull,
      );
      expect(
        PrisvaSecurityGuard.validateExternalUrl(
          'http://192.168.1.50:8096',
          allowLocalNetwork: true,
        ),
        isNotNull,
      );
      expect(
        PrisvaSecurityGuard.sanitizeText(
          '<script>evil()</script>Hello <b>Prisva</b>',
        ),
        'Hello Prisva',
      );
      expect(
        PrisvaSecurityGuard.redactSecrets('GET /3/movie?api_key=abc123456'),
        'GET /3/movie?api_key=[REDACTED]',
      );
      expect(
        PrisvaSecurityGuard.sanitizeYouTubeId('Way9Dexny3w'),
        'Way9Dexny3w',
      );
      expect(
        PrisvaSecurityGuard.sanitizeYouTubeId('https://youtu.be/Way9Dexny3w'),
        'Way9Dexny3w',
      );
      expect(PrisvaSecurityGuard.sanitizeYouTubeId('javascript:bad'), isNull);
      expect(
        PrisvaSecurityGuard.isValidTmdbCredential(
          '0123456789abcdef0123456789abcdef',
        ),
        isTrue,
      );
      expect(PrisvaSecurityGuard.isValidTmdbCredential('bad-key'), isFalse);
    },
  );

  testWidgets(
    'Unreleased Movie Detail hides Play/Download and Anime Detail switches tabs cleanly',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
            useDemoCatalogSeedProvider.overrideWithValue(true),
            mediaDetailProvider('dune-3').overrideWith((ref) async {
              final item = MockCatalogRepository().fetchCatalog().firstWhere(
                (item) => item.id == 'dune-3',
              );
              return MockCatalogRepository().fetchDetailBundle(item);
            }),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const MediaDetailScreen(mediaId: 'dune-3'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('DEC 18'), findsWidgets);
      expect(find.text('Play'), findsNothing);

      // Verify Anime detail Segmented Tabs & Filler Filter
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('frieren-details'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
            useDemoCatalogSeedProvider.overrideWithValue(true),
            mediaDetailProvider('frieren').overrideWith((ref) async {
              final item = MockCatalogRepository().fetchCatalog().firstWhere(
                (item) => item.id == 'frieren',
              );
              return MockCatalogRepository().fetchDetailBundle(item);
            }),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.emerald,
            ).toThemeData(),
            home: const MediaDetailScreen(mediaId: 'frieren'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SUB'), findsOneWidget);
      expect(find.text('DUB'), findsOneWidget);
      expect(find.text('Watch Order'), findsOneWidget);

      await tester.tap(find.text('Watch Order'));
      await tester.pumpAndSettle();
      expect(find.text('MAIN'), findsOneWidget);

      await tester.tap(find.text('Details & Cast'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(find.text('Atsumi Tanezaki'), findsWidgets);
    },
  );

  testWidgets(
    'Adaptive Landscape Player uses FakeVideoPlayerEngine and isolates mode HUDs',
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
              brightness: Brightness.dark,
              mood: PrisvaMood.crimson,
            ).toThemeData(),
            home: AdaptivePlayerScreen(
              request: PlayerLaunchRequest(
                mode: PlayerMode.anime,
                item: anime,
                title: anime.title,
                episodeLabel: 'Ep 14',
                bundle: bundle,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Skip OP (+85s) ›'), findsOneWidget);
      expect(find.text('Episodes'), findsOneWidget);

      // Open Anime4K / Audio & Subs side drawer (`PS7`)
      await tester.tap(find.bySemanticsLabel('Anime4K Sharpen'));
      await tester.pumpAndSettle();
      expect(find.text('Audio, .ASS & Anime4K'), findsOneWidget);
      expect(find.text('Japanese (SUB)'), findsOneWidget);
    },
  );

  testWidgets(
    'Library History, Offline Device Files, Sources Auth, and JSON Backup round-trip work',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureVaultProvider.overrideWithValue(vault),
          useDemoCatalogSeedProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);

      final jsonBackup = container
          .read(libraryControllerProvider.notifier)
          .exportBackupJson();
      expect(jsonBackup.contains('"app": "Prisva"'), isTrue);
      expect(
        container
            .read(libraryControllerProvider.notifier)
            .importBackupJson(jsonBackup),
        isTrue,
      );

      await container
          .read(accountSessionProvider.notifier)
          .signIn(name: 'Test User', email: 'test@prisva.app');
      expect(container.read(accountSessionProvider).isSignedIn, isTrue);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const LibraryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cloud Synced ✓'), findsOneWidget);

      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();
      expect(find.text('Severance'), findsOneWidget);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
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
      expect(find.text('+ Open Video File (.mkv / .mp4)'), findsOneWidget);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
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
      expect(find.text('Custom HTTPS TMDB Proxy (Optional)'), findsOneWidget);
      expect(find.text('AniList GraphQL'), findsOneWidget);
    },
  );
}
