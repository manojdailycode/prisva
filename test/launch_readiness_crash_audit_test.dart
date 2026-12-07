import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/updates/app_update_service.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';
import 'package:prisva_app/features/detail/collection_detail_screen.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/sources_settings/about_update_screen.dart';
import 'package:prisva_app/features/sources_settings/auth_sync_screens.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_settings_screen.dart';

class _TimeoutDioClient extends ResilientDioClient {
  _TimeoutDioClient({this.statusCode});

  final int? statusCode;

  @override
  Future<Response<dynamic>> getJson(
    Uri url, {
    Map<String, String>? headers,
    int maxRetries = 1,
    CancelToken? cancelToken,
  }) async {
    if (statusCode != null) {
      return Response<dynamic>(
        requestOptions: RequestOptions(path: url.toString()),
        statusCode: statusCode,
        data: const {'message': 'Not Found'},
      );
    }
    throw DioException(
      requestOptions: RequestOptions(path: url.toString()),
      type: DioExceptionType.connectionTimeout,
    );
  }
}

void main() {
  test(
    'Tampered SharedPreferences & corrupted JSON never crash controllers and keep valid items',
    () async {
      SharedPreferences.setMockInitialValues({
        'prisva_library_entries_v1': jsonEncode([
          {
            'mediaId': 'dune-2',
            'title': 'Dune: Part Two',
            'year': '2024', // string instead of int
            'genres': 'Sci-Fi', // string instead of List
            'score': '9',
            'status': 'completed',
          },
          'not-a-map-corrupt',
          {'title': 'missing-id'},
        ]),
        'prisva_watch_history_v1': '{invalid-json',
        'prisva_offline_files_v1': jsonEncode([
          {'id': 'f1', 'fileName': 'Frieren.S01E01.1080p.mkv', 'year': '2023'},
          42,
        ]),
        'prisva_user_sources_v1': jsonEncode([
          {
            'id': 's1',
            'name': 'Custom',
            'url': 'https://example.com/manifest.json',
            'latencyMs': '120',
            'isEnabled': 'yes',
          },
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureVaultProvider.overrideWithValue(vault),
        ],
      );
      addTearDown(container.dispose);

      final lib = container.read(libraryControllerProvider);
      expect(lib.entries, hasLength(1));
      expect(lib.entries.first.item.year, 2024);
      expect(lib.entries.first.score, 9);
      expect(lib.history, isEmpty);

      final offline = container.read(offlineControllerProvider);
      expect(offline.localFiles, hasLength(1));
      expect(offline.localFiles.first.year, 2023);

      final sources = container.read(sourcesControllerProvider);
      expect(sources, hasLength(1));
      expect(sources.first.latencyMs, 120);

      // Path traversal local file is rejected safely
      final badLocal = container
          .read(offlineControllerProvider.notifier)
          .addLocalFile(path: '../../etc/passwd', fileName: 'passwd');
      expect(badLocal.id, 'invalid');
    },
  );

  test(
    'Network timeout and HTTP 404 errors degrade cleanly in TMDB & AppUpdateService',
    () async {
      final timeoutClient = _TimeoutDioClient();
      final tmdb = TmdbMetadataService(timeoutClient);

      final trending = await tmdb.fetchTrendingAndUpcoming(
        apiKey: '0123456789abcdef0123456789abcdef',
      );
      final search = await tmdb.searchMulti(
        query: 'Dune',
        apiKey: '0123456789abcdef0123456789abcdef',
      );
      expect(trending, isEmpty);
      expect(search, isEmpty);

      final updateTimeout = await AppUpdateService(
        timeoutClient,
      ).checkForUpdates();
      expect(updateTimeout.status, UpdateCheckStatus.error);
      expect(updateTimeout.message, isNotEmpty);

      final update404 = await AppUpdateService(
        _TimeoutDioClient(statusCode: 404),
      ).checkForUpdates();
      expect(update404.status, UpdateCheckStatus.error);
    },
  );

  testWidgets(
    'SignInScreen & AddSourceSheet validate wrong inputs and stay overflow-free with keyboard',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();

      // 5-inch small screen + keyboard bottom inset
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const SignInScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Sign In').last);
      await tester.tap(find.text('Sign In').last);
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address.'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'user@prisva.app');
      await tester.enterText(find.byType(TextField).at(1), '123');
      await tester.ensureVisible(find.text('Sign In').last);
      await tester.tap(find.text('Sign In').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Password must be at least 6 characters.'),
        findsOneWidget,
      );

      // AddSourceSheet SSRF validation & double-tap safety on 6.7-inch screen
      tester.view.physicalSize = const Size(430, 932);
      tester.view.viewInsets = FakeViewPadding.zero;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.crimson,
            ).toThemeData(),
            home: const SourcesSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add Source'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).at(1),
        'http://127.0.0.1:8080/evil.json',
      );
      await tester.tap(find.text('Validate & Add Source'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Blocked'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    },
  );

  testWidgets(
    'AboutPrisvaScreen & CollectionDetailScreen render cleanly on 5-inch and 6.7-inch screens',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();

      for (final size in [const Size(320, 640), const Size(430, 932)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              secureVaultProvider.overrideWithValue(vault),
            ],
            child: MaterialApp(
              theme: PrisvaTokens.resolve(
                brightness: Brightness.dark,
                mood: PrisvaMood.emerald,
              ).toThemeData(),
              home: const AboutPrisvaScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Prisva Cinema'), findsOneWidget);
        expect(find.text('Check'), findsOneWidget);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              secureVaultProvider.overrideWithValue(vault),
            ],
            child: MaterialApp(
              theme: PrisvaTokens.resolve(
                brightness: Brightness.light,
                mood: PrisvaMood.bronze,
              ).toThemeData(),
              home: const CollectionDetailScreen(collectionId: 10),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Collection unavailable'), findsOneWidget);
      }
      tester.view.reset();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    },
  );
}
