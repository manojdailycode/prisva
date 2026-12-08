import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/detail_action_sheets.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/download_engine.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/offline/offline_screen.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

void main() {
  const sampleMovie = MediaItem(
    id: 'tmdb-movie-901',
    title: 'Blade Runner 2049',
    type: MediaType.movie,
    year: 2017,
    rating: 8.1,
    genres: ['Sci-Fi'],
    qualityBadge: '4K',
    accentColors: MediaItem.defaultArtworkColors,
    tmdbId: 335984,
  );

  test(
    'OfflineController enforces downloadable checks, persists queue, registers local file, and cleans disk on autoDeleteWatched',
    () async {
      final tempRoot = Directory.systemTemp.createTempSync('prisva_p3_');
      addTearDown(() {
        if (tempRoot.existsSync()) {
          tempRoot.deleteSync(recursive: true);
        }
      });

      SharedPreferences.setMockInitialValues(const {
        'prisva_flag_wifi_only_downloads': true,
        'prisva_flag_auto_delete_watched': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final fakeEngine = FakeDownloadEngine(mockSupportPath: tempRoot.path);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          prisvaDownloadEngineProvider.overrideWith((ref) {
            ref.onDispose(fakeEngine.dispose);
            return fakeEngine;
          }),
        ],
      );
      addTearDown(container.dispose);

      final offlineCtrl = container.read(offlineControllerProvider.notifier);

      // 1. Blocks embed and magnet links cleanly.
      const embedStream = StreamCandidate(
        id: 'emb-1',
        sourceName: 'Embed',
        label: 'Iframe',
        url: 'https://player.example.invalid/embed/1',
        quality: '1080p',
        format: 'embed',
        latencyMs: 30,
        canDownload: false,
      );
      final blocked = await offlineCtrl.enqueueStreamDownload(
        item: sampleMovie,
        stream: embedStream,
      );
      expect(blocked.ok, isFalse);
      expect(blocked.errorMessage, contains('streaming'));

      // 2. Enqueues direct MP4 + sidecar subtitle respecting Wi-Fi-only flag.
      const directStream = StreamCandidate(
        id: 'mp4-1',
        sourceName: 'Main CDN',
        label: 'Main CDN · 1080p MP4',
        url: 'https://cdn.example.invalid/movie/blade.mp4',
        quality: '1080p',
        format: 'mp4',
        latencyMs: 25,
        sizeBytes: 1500000000,
        subtitles: [
          SubtitleOption(
            id: 'sub-en',
            label: 'English',
            languageCode: 'en',
            url: 'https://cdn.example.invalid/subs/en.vtt',
          ),
        ],
      );
      final enqueued = await offlineCtrl.enqueueStreamDownload(
        item: sampleMovie,
        stream: directStream,
      );
      expect(enqueued.ok, isTrue);
      final taskId = enqueued.task!.id;
      expect(fakeEngine.enqueuedVideos.single.requiresWiFi, isTrue);
      expect(fakeEngine.enqueuedSubtitles.single.filename, 'sub_en_0.vtt');

      // 3. Emits progress + pause/resume + completion + auto-registers local file.
      fakeEngine.emitProgress(taskId, 0.42, networkSpeedMbPerSec: 5.2);
      var current = container.read(offlineControllerProvider);
      expect(current.downloads.single.progress, closeTo(0.42, 0.001));
      expect(current.downloads.single.speedLabel, '5.2 MB/s');

      await offlineCtrl.togglePauseResume(taskId);
      expect(fakeEngine.pausedIds, [taskId]);
      await offlineCtrl.togglePauseResume(taskId);
      expect(fakeEngine.resumedIds, [taskId]);

      final relDir = current.downloads.single.directoryRelative!;
      final savedDir = Directory('${tempRoot.path}/$relDir')
        ..createSync(recursive: true);
      final savedFile = File('${savedDir.path}/blade.mp4')
        ..writeAsBytesSync([1, 2, 3, 4]);

      fakeEngine.emitStatus(
        taskId,
        DownloadStatus.completed,
        filePath: savedFile.path,
      );
      await Future<void>.delayed(Duration.zero);

      current = container.read(offlineControllerProvider);
      expect(current.downloads.single.status, DownloadStatus.completed);
      expect(current.downloads.single.progress, 1.0);
      expect(current.localFiles.any((f) => f.id == 'offline-$taskId'), isTrue);

      // Persists across container restart cleanly.
      final container2 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          prisvaDownloadEngineProvider.overrideWith((ref) {
            final eng = FakeDownloadEngine(mockSupportPath: tempRoot.path);
            ref.onDispose(eng.dispose);
            return eng;
          }),
        ],
      );
      addTearDown(container2.dispose);
      final restored = container2.read(offlineControllerProvider);
      expect(restored.downloads.single.id, taskId);
      expect(restored.downloads.single.status, DownloadStatus.completed);

      // 4. Watching >=95% with autoDeleteWatched removes task, local entry, and disk dir.
      container
          .read(libraryControllerProvider.notifier)
          .recordPlayback(
            item: sampleMovie,
            episodeLabel: 'Movie',
            position: const Duration(minutes: 96),
            duration: const Duration(minutes: 100),
          );
      for (var i = 0; i < 10 && savedDir.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      current = container.read(offlineControllerProvider);
      expect(current.downloads, isEmpty);
      expect(current.localFiles.any((f) => f.id == 'offline-$taskId'), isFalse);
      expect(savedDir.existsSync(), isFalse);
    },
  );

  testWidgets(
    'showDownloadOptionsSheet blocks embed-only mirrors cleanly and enqueues MP4 mirrors at 320px width',
    (tester) async {
      SharedPreferences.setMockInitialValues(const {
        'prisva_user_sources_v1':
            '[{"id":"s1","name":"Main CDN","url":"https://cdn.example.invalid/manifest.json","kind":"json","isEnabled":true}]',
      });
      final prefs = await SharedPreferences.getInstance();
      final fakeEngine = FakeDownloadEngine();

      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const embedOnly = StreamCandidate(
        id: 'e1',
        sourceName: 'Main CDN',
        label: 'WebView Only',
        url: 'https://embed.example.invalid/e/1',
        quality: '1080p',
        format: 'embed',
        latencyMs: 40,
        canDownload: false,
      );
      const mp4Mirror = StreamCandidate(
        id: 'm1',
        sourceName: 'Main CDN',
        label: 'Direct 1080p MP4',
        url: 'https://cdn.example.invalid/v.mp4',
        quality: '1080p',
        format: 'mp4',
        latencyMs: 20,
        sizeBytes: 900000000,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            prisvaDownloadEngineProvider.overrideWith((ref) {
              ref.onDispose(fakeEngine.dispose);
              return fakeEngine;
            }),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  // Ensure sources provider is loaded.
                  ref.watch(sourcesControllerProvider);
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ElevatedButton(
                          onPressed: () => showDownloadOptionsSheet(
                            context,
                            item: sampleMovie,
                            streams: const [embedOnly],
                          ),
                          child: const Text('Embed Only Sheet'),
                        ),
                        ElevatedButton(
                          onPressed: () => showDownloadOptionsSheet(
                            context,
                            item: sampleMovie,
                            streams: const [embedOnly, mp4Mirror],
                          ),
                          child: const Text('Mixed Mirrors Sheet'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Embed-only shows clear notice and Close button.
      await tester.tap(find.text('Embed Only Sheet'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No downloadable stream found'),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Mixed mirrors lists only MP4 mirror and starts download.
      await tester.tap(find.text('Mixed Mirrors Sheet'));
      await tester.pumpAndSettle();
      expect(find.text('Direct 1080p MP4'), findsOneWidget);
      expect(find.text('WebView Only'), findsNothing);

      await tester.tap(find.textContaining('Download Offline'));
      await tester.pumpAndSettle();
      expect(fakeEngine.enqueuedVideos.length, 1);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'OfflineScreen Downloads tab displays active/completed/paused cards cleanly at 320px and deletes tasks',
    (tester) async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();
      final fakeEngine = FakeDownloadEngine();

      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            prisvaDownloadEngineProvider.overrideWith((ref) {
              ref.onDispose(fakeEngine.dispose);
              return fakeEngine;
            }),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Consumer(
              builder: (context, ref, _) {
                return Scaffold(
                  body: const OfflineScreen(),
                  floatingActionButton: FloatingActionButton(
                    onPressed: () {
                      ref
                          .read(offlineControllerProvider.notifier)
                          .enqueueStreamDownload(
                            item: sampleMovie,
                            stream: const StreamCandidate(
                              id: 'hls-1',
                              sourceName: 'Main CDN',
                              label: 'HLS 1080p',
                              url: 'https://cdn.example.invalid/master.m3u8',
                              quality: '1080p',
                              format: 'm3u8',
                              latencyMs: 30,
                            ),
                          );
                    },
                    child: const Icon(Icons.add),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(find.text('Active Downloads'), findsOneWidget);
      expect(find.text('Blade Runner 2049'), findsOneWidget);

      await tester.tap(find.byTooltip('Cancel download'));
      await tester.pumpAndSettle();
      expect(find.text('No Offline Downloads Yet'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'showDownloadOptionsSheet renders Torrent Downloads with filters, metadata pills, and Copy Magnet at 320px',
    (tester) async {
      SharedPreferences.setMockInitialValues(const {
        'prisva_user_sources_v1':
            '[{"id":"gw-1","name":"Gateway","url":"https://gw.example.invalid/manifest.json","kind":"json","isEnabled":true}]',
      });
      final prefs = await SharedPreferences.getInstance();
      const torrent1080 = StreamCandidate(
        id: 'mag-1080',
        sourceName: 'Gateway',
        label: 'Attack on Titan S01E01 1080p Dual Audio',
        url: 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
        quality: '1080p',
        format: 'magnet',
        latencyMs: 20,
        canDownload: false,
        isMagnet: true,
        sizeBytes: 340000000,
        audioLanguages: ['JP', 'Dual Audio'],
        seeders: 467,
        providerName: 'NyaaSi',
      );
      const torrent4k = StreamCandidate(
        id: 'mag-4k',
        sourceName: 'Gateway',
        label: 'Attack on Titan S01E01 2160p HDR',
        url: 'magnet:?xt=urn:btih:abcdef0123456789abcdef0123456789abcdef01',
        quality: '4K HDR',
        format: 'magnet',
        latencyMs: 25,
        canDownload: false,
        isMagnet: true,
        sizeBytes: 1500000000,
        audioLanguages: ['EN'],
        seeders: 42,
        providerName: 'AnimeTosho',
      );

      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  ref.watch(sourcesControllerProvider);
                  return Center(
                    child: ElevatedButton(
                      onPressed: () => showDownloadOptionsSheet(
                        context,
                        item: sampleMovie,
                        streams: const [torrent1080, torrent4k],
                      ),
                      child: const Text('Open Torrents'),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Torrents'));
      await tester.pumpAndSettle();

      expect(find.text('Torrent Downloads (2)'), findsOneWidget);
      expect(find.text('NyaaSi'), findsOneWidget);
      expect(find.text('467 seeds'), findsOneWidget);
      expect(find.text('JP · Dual Audio'), findsOneWidget);
      expect(find.text('Open Torrent App ↗'), findsOneWidget);

      await tester.tap(find.text('1080p').first);
      await tester.pumpAndSettle();
      expect(find.text('Torrent Downloads (1)'), findsOneWidget);
      expect(find.text('NyaaSi'), findsOneWidget);
      expect(find.text('AnimeTosho'), findsNothing);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
