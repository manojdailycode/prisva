import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/firebase/prisva_firebase_service.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/updates/app_update_service.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/data/metadata/anilist_account_service.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/notifications/notifications_screen.dart';
import 'package:prisva_app/features/notifications/release_alerts_sign_in_sheet.dart';
import 'package:prisva_app/features/sources_settings/about_update_screen.dart';
import 'package:prisva_app/features/sources_settings/auth_sync_screens.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

class _EmptyLiveCatalogNotifier extends LiveCatalogNotifier {
  @override
  Future<List<MediaItem>> build() async => const <MediaItem>[];
}

void main() {
  test('PrisvaFirebaseService fails gracefully without crashing when uninitialized', () async {
    final service = PrisvaFirebaseService();
    expect(service.isReady, isFalse);
    expect(service.currentUser, isNull);

    final googleRes = await service.signInWithGoogle();
    expect(googleRes.success, isFalse);
    expect(googleRes.errorMessage, isNotEmpty);

    final emailRes = await service.signInOrRegisterWithEmail(
      email: 'user@prisva.app',
      password: 'password123',
      createAccount: false,
    );
    expect(emailRes.success, isFalse);
    expect(emailRes.errorMessage, isNotEmpty);
  });

  test('PrisvaFirebaseService.mergeByTimestamp resolves local edits vs cloud edits without data loss', () {
    const olderRemote = LibraryEntry(
      mediaId: 'dune-2',
      item: MediaItem(
        id: 'dune-2',
        title: 'Dune: Part Two',
        type: MediaType.movie,
        year: 2024,
        rating: 8.8,
        genres: ['Sci-Fi'],
        qualityBadge: '4K',
        synopsis: '',
        accentColors: [Color(0xFF101218), Color(0xFF282B36)],
      ),
      status: LibraryStatus.watching,
      updatedAtMs: 1000,
    );
    final newerLocalEdit = LibraryEntry(
      mediaId: 'dune-2',
      item: olderRemote.item,
      status: LibraryStatus.completed,
      score: 9,
      updatedAtMs: 2500,
    );
    const cloudOnlyItem = LibraryEntry(
      mediaId: 'frieren',
      item: MediaItem(
        id: 'frieren',
        title: 'Frieren',
        type: MediaType.anime,
        year: 2023,
        rating: 9.1,
        genres: ['Fantasy'],
        qualityBadge: '1080p',
        synopsis: '',
        accentColors: [Color(0xFF101218), Color(0xFF282B36)],
      ),
      status: LibraryStatus.watching,
      updatedAtMs: 1500,
    );
    const localOnlyItem = LibraryEntry(
      mediaId: 'severance',
      item: MediaItem(
        id: 'severance',
        title: 'Severance',
        type: MediaType.series,
        year: 2022,
        rating: 8.9,
        genres: ['Drama'],
        qualityBadge: '4K',
        synopsis: '',
        accentColors: [Color(0xFF101218), Color(0xFF282B36)],
      ),
      status: LibraryStatus.planning,
      updatedAtMs: 2000,
    );

    final result = PrisvaFirebaseService.mergeByTimestamp<LibraryEntry>(
      local: [newerLocalEdit, localOnlyItem],
      remoteById: {'dune-2': olderRemote, 'frieren': cloudOnlyItem},
      idOf: (e) => e.mediaId,
      updatedAtOf: (e) => e.updatedAtMs,
    );

    // Merged keeps all 3 distinct items, with newerLocalEdit winning for dune-2
    expect(result.merged.length, 3);
    final mergedDune = result.merged.firstWhere((e) => e.mediaId == 'dune-2');
    expect(mergedDune.status, LibraryStatus.completed);
    expect(mergedDune.score, 9);
    // Both newerLocalEdit and localOnlyItem should be scheduled to push to Firestore
    expect(result.toPush.map((e) => e.mediaId).toSet(), {
      'dune-2',
      'severance',
    });
  });

  test('AccountSessionController sync toggles, cloud alerts reset, & backup importBackupJson restore library + history', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    await container
        .read(accountSessionProvider.notifier)
        .signIn(name: 'Prisva Tester', email: 'tester@prisva.app');
    await container
        .read(accountSessionProvider.notifier)
        .setSyncToggles(watchlist: false, sources: true, history: false);

    final account = container.read(accountSessionProvider);
    expect(account.isSignedIn, isTrue);
    expect(account.displayName, 'Prisva Tester');
    expect(account.syncWatchlist, isFalse);
    expect(account.syncHistory, isFalse);
    expect(account.syncSources, isTrue);
    expect(
      container.read(notificationsControllerProvider).cloudAlertsSignedIn,
      isTrue,
    );

    final libCtrl = container.read(libraryControllerProvider.notifier);
    const testMedia = MediaItem(
      id: 'tmdb-movie-99',
      title: 'Synced Feature',
      type: MediaType.movie,
      year: 2026,
      rating: 8.5,
      genres: ['Sci-Fi'],
      qualityBadge: '4K',
      synopsis: 'Synced from Firestore',
      accentColors: [Color(0xFF101218), Color(0xFF282B36)],
    );
    libCtrl.setStatus(testMedia, LibraryStatus.watching);
    libCtrl.recordPlayback(
      item: testMedia,
      episodeLabel: 'Feature Film',
      position: const Duration(minutes: 12),
      duration: const Duration(minutes: 120),
    );

    final backupJson = libCtrl.exportBackupJson();
    libCtrl.removeEntry('tmdb-movie-99');
    libCtrl.clearHistory();
    expect(container.read(libraryControllerProvider).entries, isEmpty);
    expect(container.read(libraryControllerProvider).history, isEmpty);

    expect(libCtrl.importBackupJson(backupJson), isTrue);
    expect(
      container.read(libraryControllerProvider).entries.single.mediaId,
      'tmdb-movie-99',
    );
    expect(
      container.read(libraryControllerProvider).history.single.mediaId,
      'tmdb-movie-99',
    );

    await container.read(accountSessionProvider.notifier).signOut();
    expect(container.read(accountSessionProvider).isSignedIn, isFalse);
    expect(
      container.read(notificationsControllerProvider).cloudAlertsSignedIn,
      isFalse,
    );
  });

  testWidgets(
    'SignInScreen validates email/password, ignores Apple login, and switches between Sign In and Create Account',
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
            home: const SignInScreen(),
          ),
        ),
      );

      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Continue with Apple'), findsNothing);
      expect(find.text('Display name (optional)'), findsNothing);

      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();
      expect(find.text('Display name (optional)'), findsOneWidget);
      expect(find.text('Create Prisva Account'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Email address'),
        'invalid-email',
      );
      await tester.ensureVisible(find.text('Create Prisva Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Prisva Account'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address.'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Email address'),
        'user@prisva.app',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Password (min 6 chars)'),
        '123',
      );
      await tester.ensureVisible(find.text('Create Prisva Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Prisva Account'));
      await tester.pumpAndSettle();
      expect(
        find.text('Password must be at least 6 characters.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ReleaseAlertsSignInSheet adapts CTA when user is already signed in',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'prisva_account_signed_in': true,
        'prisva_account_name': 'Prisva Tester',
        'prisva_account_email': 'tester@prisva.app',
      });
      final prefs = await SharedPreferences.getInstance();

      final futureItem = MediaItem(
        id: 'upcoming-1',
        title: 'Avengers: Doomsday',
        type: MediaType.movie,
        year: 2026,
        rating: 8.9,
        genres: const ['Sci-Fi'],
        qualityBadge: '4K',
        releaseDate: DateTime.now().add(const Duration(days: 10)),
        synopsis: '',
        accentColors: const [Color(0xFF101218), Color(0xFF282B36)],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        showReleaseAlertsSignInSheet(ctx, item: futureItem),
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

      expect(find.text('Enable Cloud Release Alert'), findsOneWidget);
      expect(find.text('Use Email / Password instead'), findsNothing);
    },
  );

  test('AniListAccountService.parseMediaListCollection maps anime progress, scores & statuses cleanly', () {
    final parsed = AniListAccountService.parseMediaListCollection(const [
      {
        'status': 'CURRENT',
        'entries': [
          {
            'status': 'CURRENT',
            'score': 9,
            'progress': 8,
            'updatedAt': 1760000000,
            'media': {
              'id': 154587,
              'title': {
                'english': 'Frieren: Beyond Journey\'s End',
                'romaji': 'Sousou no Frieren',
              },
              'episodes': 28,
              'duration': 24,
              'averageScore': 91,
              'seasonYear': 2023,
              'genres': ['Adventure', 'Fantasy'],
              'coverImage': {
                'extraLarge': 'https://s4.anilist.co/file/cover/frieren.jpg',
              },
              'studios': {
                'nodes': [
                  {'name': 'Madhouse'},
                ],
              },
            },
          },
        ],
      },
      {
        'status': 'COMPLETED',
        'entries': [
          {
            'status': 'COMPLETED',
            'score': 10,
            'progress': 12,
            'updatedAt': 1760000500,
            'media': {
              'id': 151807,
              'title': {'romaji': 'Solo Leveling'},
              'episodes': 12,
              'averageScore': 83,
              'seasonYear': 2024,
              'genres': ['Action'],
              'coverImage': {
                'large': 'https://s4.anilist.co/file/cover/solo.jpg',
              },
            },
          },
        ],
      },
    ]);

    expect(parsed.length, 2);
    expect(parsed[0].mediaId, 'al-154587');
    expect(parsed[0].item.anilistId, 154587);
    expect(parsed[0].status, LibraryStatus.watching);
    expect(parsed[0].episodesWatched, 8);
    expect(parsed[0].totalEpisodes, 28);
    expect(parsed[0].progressLabel, 'Ep 8/28');
    expect(parsed[0].score, 9);

    expect(parsed[1].mediaId, 'al-151807');
    expect(parsed[1].status, LibraryStatus.completed);
    expect(parsed[1].progressFraction, 1.0);
  });

  test('Prisva v2 Backup export & importFullBackupJson restores library, history, sources & alerts', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    final libCtrl = container.read(libraryControllerProvider.notifier);
    const anime = MediaItem(
      id: 'al-21',
      anilistId: 21,
      title: 'One Piece',
      type: MediaType.anime,
      year: 1999,
      rating: 8.8,
      genres: ['Action'],
      qualityBadge: '1080p',
      synopsis: '',
      accentColors: [Color(0xFF101218), Color(0xFF282B36)],
    );
    libCtrl.setStatus(anime, LibraryStatus.watching);
    libCtrl.recordPlayback(
      item: anime,
      episodeLabel: 'Ep 1',
      position: const Duration(minutes: 5),
      duration: const Duration(minutes: 24),
    );

    final rawBackup = libCtrl.exportBackupJson(
      sources: const [
        SourcePluginConfig(
          id: 'src-backup-1',
          name: 'Backup Feed',
          url: 'https://example.com/manifest.json',
          kind: SourceKind.json,
        ),
      ],
      alerts: const [
        PrisvaNotificationItem(
          id: 'rem-upcoming-1',
          mediaId: 'upcoming-1',
          title: 'Avengers: Doomsday',
          subtitle: 'Releases Dec 16',
          timeLabel: 'DEC 16',
          isUnread: false,
          isReleasedNow: false,
          category: NotificationCategory.upcoming,
        ),
      ],
    );

    libCtrl.removeEntry('al-21');
    libCtrl.clearHistory();

    final result = libCtrl.importFullBackupJson(rawBackup);
    expect(result.ok, isTrue);
    expect(result.restoredLibraryCount, 1);
    expect(result.restoredHistoryCount, 1);
    expect(result.sources.single.id, 'src-backup-1');
    expect(result.alerts.single.mediaId, 'upcoming-1');
  });

  test('AppUpdateService compares semantic versions & parses GitHub Releases APK payloads cleanly', () {
    expect(AppUpdateService.isRemoteVersionNewer('1.0.0', 'v1.0.1'), isTrue);
    expect(AppUpdateService.isRemoteVersionNewer('1.0.0', 'v1.1.0'), isTrue);
    expect(AppUpdateService.isRemoteVersionNewer('1.0.0', 'v1.0.0'), isFalse);
    expect(AppUpdateService.isRemoteVersionNewer('1.2.0', 'v1.1.9'), isFalse);

    final info = AppUpdateService.parseReleasePayload({
      'tag_name': 'v1.0.1',
      'body': '- Improved AniList two-way sync',
      'html_url': 'https://github.com/prisva-cinema/prisva/releases/tag/v1.0.1',
      'assets': [
        {
          'name': 'SHA256SUMS.txt',
          'browser_download_url': 'https://github.com/prisva-cinema/prisva/releases/download/v1.0.1/SHA256SUMS.txt',
        },
        {
          'name': 'Prisva-v1.0.1-x86_64.apk',
          'size': 52428800,
          'browser_download_url': 'https://github.com/manojdailycode/prisva/releases/download/v1.0.1/Prisva-v1.0.1-x86_64.apk',
        },
        {
          'name': 'Prisva-v1.0.1-arm64-v8a.apk',
          'size': 41943040,
          'browser_download_url': 'https://github.com/manojdailycode/prisva/releases/download/v1.0.1/Prisva-v1.0.1-arm64-v8a.apk',
        },
        {
          'name': 'Prisva-v1.0.1-universal.apk',
          'size': 104857600,
          'browser_download_url': 'https://github.com/manojdailycode/prisva/releases/download/v1.0.1/Prisva-v1.0.1-universal.apk',
        },
      ],
    });
    expect(info, isNotNull);
    expect(info!.latestTag, 'v1.0.1');
    expect(info.apkFileName, 'Prisva-v1.0.1-arm64-v8a.apk');
    expect(info.apkSizeMb, closeTo(40.0, 0.1));
    expect(
      info.apkDownloadUrl,
      'https://github.com/manojdailycode/prisva/releases/download/v1.0.1/Prisva-v1.0.1-arm64-v8a.apk',
    );
  });

  testWidgets(
    'AboutPrisvaScreen renders Open Source, Update Checker & License tiles cleanly',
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
            home: const AboutPrisvaScreen(),
          ),
        ),
      );

      expect(find.text('About & Updates'), findsOneWidget);
      expect(find.text('Check for App Updates'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Source Code (GitHub)'),
        240,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Source Code (GitHub)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Open Source License (GNU GPL v3.0)'),
        240,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Open Source License (GNU GPL v3.0)'), findsOneWidget);
      expect(find.text('Third-Party Packages & Attribution'), findsNothing);
    },
  );

  testWidgets(
    'NotificationsController persists reminder posterUrl and NotificationsScreen renders artwork',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final futureItem = MediaItem(
        id: 'tmdb-movie-doomsday',
        title: 'Avengers: Doomsday',
        type: MediaType.movie,
        year: 2026,
        rating: 0,
        genres: const ['Action', 'Sci-Fi'],
        qualityBadge: 'IMAX',
        accentColors: MediaItem.defaultArtworkColors,
        posterUrl: 'https://image.tmdb.org/t/p/w500/doomsday.jpg',
        releaseDate: DateTime.now().add(const Duration(days: 10)),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          useDemoCatalogSeedProvider.overrideWithValue(false),
          liveCatalogProvider.overrideWith(_EmptyLiveCatalogNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(notificationsControllerProvider.notifier)
          .enableReminder(futureItem, withCloudSync: false);

      final savedItems = container.read(notificationsControllerProvider).items;
      expect(savedItems, hasLength(1));
      expect(
        savedItems.first.posterUrl,
        'https://image.tmdb.org/t/p/w500/doomsday.jpg',
      );

      final rehydrated = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          useDemoCatalogSeedProvider.overrideWithValue(false),
          liveCatalogProvider.overrideWith(_EmptyLiveCatalogNotifier.new),
        ],
      );
      addTearDown(rehydrated.dispose);
      expect(
        rehydrated.read(notificationsControllerProvider).items.first.posterUrl,
        'https://image.tmdb.org/t/p/w500/doomsday.jpg',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: rehydrated,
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

      expect(find.text('Avengers: Doomsday'), findsOneWidget);
      final artwork = tester.widget<PrisvaArtworkSurface>(
        find.byType(PrisvaArtworkSurface),
      );
      expect(artwork.imageUrl, 'https://image.tmdb.org/t/p/w500/doomsday.jpg');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    },
  );

  test('AccountSessionController.signOut wipes user alerts and pending sync retry flag', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final vault = InMemorySecureVault();

    final futureItem = MediaItem(
      id: 'tmdb-movie-upcoming-1',
      title: 'Upcoming Test Film',
      type: MediaType.movie,
      year: 2027,
      rating: 0,
      genres: const ['Sci-Fi'],
      qualityBadge: '4K',
      accentColors: MediaItem.defaultArtworkColors,
      releaseDate: DateTime.now().add(const Duration(days: 15)),
    );

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        secureVaultProvider.overrideWithValue(vault),
        useDemoCatalogSeedProvider.overrideWithValue(false),
        liveCatalogProvider.overrideWith(_EmptyLiveCatalogNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(accountSessionProvider.notifier)
        .signIn(name: 'User A', email: 'a@prisva.app');
    await container
        .read(notificationsControllerProvider.notifier)
        .enableReminder(futureItem, withCloudSync: true);
    container.read(cloudSyncPendingRetryProvider.notifier).state = true;

    expect(container.read(notificationsControllerProvider).items, hasLength(1));
    expect(container.read(cloudSyncPendingRetryProvider), isTrue);

    await container.read(accountSessionProvider.notifier).signOut();

    expect(container.read(accountSessionProvider).isSignedIn, isFalse);
    expect(container.read(notificationsControllerProvider).items, isEmpty);
    expect(
      container.read(notificationsControllerProvider).cloudAlertsSignedIn,
      isFalse,
    );
    expect(container.read(cloudSyncPendingRetryProvider), isFalse);
    expect(prefs.getString('prisva_notifications_v1'), isNull);
  });
}
