# Prisva Flutter App — Changelog

All notable changes to **Prisva** (`prisva_app`) are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [1.1.0] - 2026-12-25

### Added
- **Crystal Liquid Glass Chrome & Full-Width Drag-Switch Dock (`PrisvaGlassActionCluster` & `LiquidDock`):**
  - Grouped Home and Discover header Notification & Profile controls inside a crystal-clear translucent `PrisvaGlassActionCluster` pill (`GlassStyle.crystal` with zero opaque white/black fill, high-contrast dark glyphs in Light Mode, and soft rim in Dark OLED).
  - Expanded `LiquidDock` cleanly across full horizontal bar width (eliminating shrink artifacts) with smooth horizontal drag-to-switch gestures and haptic ticks across tabs.
- **Shape-Matched Loading & Detail Skeletons (`PrisvaSkeletonBlock` & `PrisvaBrandedLoader`):**
  - Replaced static logo/text placeholders with aspect-matched shimmer skeletons across Home rails, Browse grids, Search, Detail casts/episodes, and Person filmographies while honoring `MediaQuery.disableAnimationsOf`.
- **Persistent Recent Searches & Offline Header Encryption:**
  - Persisted recent searches in `UniversalSearchController` (`prisva_recent_searches_v1`) while skipping persistence when `incognitoMode` is enabled.
  - Persisted `DownloadTask.filename` and moved sensitive download request headers into `SecureVault` (`prisva_dl_headers_<taskId>`, deleted cleanly on completion/cancel), plus throttled progress saves (`>= 0.05`).
- **Sync Tombstones, Coalescing & Controller Diagnostics:**
  - Added deletion tombstones (`prisva_deleted_tombstones_v1`), `mergeByTimestamp` deletion propagation (`toDeleteIds`), chunked Firestore batches (`450` ops/batch), `_inFlightSync` coalescing in `AccountSessionController.syncNow()`, and full local user-data cleanup on `signOut()` and `deleteCloudAccount()`.
  - Moved live API diagnostic probes (`Test All APIs`) out of UI widgets into `MetadataCredentialsController.runDiagnostics()` (`MetadataDiagnosticResult`).
- **Native Trailer Resolution & `media_kit` Playback (`TrailerResolverService` & `InAppTrailerSheet`):**
  - Lazily resolves YouTube trailer IDs for Home/Browse TMDB cards (`/movie/{id}/videos`, `/tv/{id}/videos` with `en-US` fallback) and AniList/Jikan anime PVs, plus YouTube search fallback.
  - Extracts direct video streams via `youtube_explode_dart` for native `media_kit` playback in a minimal cinema popup with Fit/Fill video zoom, seek slider, mute/unmute, single-stream fullscreen handoff, `DohResolver` protection for YouTube/`googlevideo.com` hosts, and `youtube-nocookie.com` / YouTube search fallback.
- **Universal Color Engine & 5 Design Style Presets (`PrisvaTokens` v2, `ThemeController` v2, `AppearanceScreen`):**
  - Added 4 curated moods (`Cyber Cyan`, `Royal Amethyst`, `Sunset Coral`, `Electric Cobalt`) alongside the original 4 moods, plus a full **Universal Custom Color Studio** (`flex_color_picker` color wheel/hex/RGB for Primary, Secondary, Canvas, and Card Surface) with `flex_seed_scheme` / WCAG `>= 4.5:1` contrast auto-balancing, OLED Pure Black (`#000000`), and JSON theme save/export/import.
  - Added 5 selectable Design Presets (`Liquid Glass`, `OLED Cinema`, `Editorial Minimal`, `Material 3`, `Neon Depth`), blur (`0–24px`) & opacity sliders, and 4 One-Tap Studio Presets.
- **Relocated Hero Category Bar, Play Trailer CTA & Multi-Ratio Cards:**
  - Moved `All | Movies | Series | Anime` out of the hero artwork into a clean **Top Segmented Bar** (or **Below Hero** / **Hidden** via Settings), added explicit **`▶ Trailer` pill CTA**, `56%–62%` responsive hero heights, tablet split-editorial hero, 3D framed carousel peek, and dynamic poster ambient color bleed (`ColorScheme.fromImageProvider`).
  - Added `3:4` **`Top10RankedCard`**, `16:9` **`SpotlightWideCard`** (with 3D touch tilt & Trailer chip), user-selectable Card Size (`Compact`, `Balanced`, `Large`) & Corner Roundness, and collision-safe **`Hero`** poster-to-detail transitions.
- **Multi-Style Bottom Navigation (`LiquidDock`):**
  - Added 5 selectable Bottom Nav styles (`Liquid Pill`, `Docked Bar`, `Floating Dots`, `Material 3`, `Minimal Pill`), customizable Search placement (`Floating`, `In Bar`, `Top Bar`), tab label modes, hidden tab toggles, and scroll behaviors (`Minimize`, `Auto-Hide`, `Pinned`).

### Fixed & Hardened
- **Duplicate Search Action & Unrated `★ 0.0` Card Leaks:** Hid the top-right Discover header search icon when `navSearchPlacement == detachedCircle`, and suppressed `★ 0.0` ratings in `PosterCard`.
- **Glass Surface Performance (`GlassSurface` & `GlassContainer`):** Unified both widgets behind a single `RepaintBoundary`-isolated surface with clamped `blurSigma <= 24.0` and `Material` wrappers for `ListTile` / `SwitchListTile` ink splashes.
- **Sync, Security & Concurrency Guards:**
  - Added `_isLaunchingPlayer` and `_backupBusy` double-tap guards on player launch and backup export/import.
  - Redacted `X-Emby-Token` / `X-Plex-Token` headers (`PrisvaSecurityGuard`) and stripped them on cross-origin redirects; hardened `postJson` SSRF/DNS validation, cookie stripping, `429` retry backoff, and 2MB early cap.
  - Enabled `DohResolver` `enforceSocketIpGuard: true` & `Uri.https(...)`, tightened `EmbedWebViewPlayer` off-origin subframe & `postMessage` checks plus popup/clickjacking interception, added keystore read recovery in `KeystoreSecureVault`, added Keystore-backed `Authorization: Bearer` source auth + `401`/`403` diagnostics, upgraded `_evaluateDeclarativeJsScript` to evaluate dynamic `.env`-driven `embeds` & `directStreams` `/extension.js` payloads, upgraded in-app Backend Templates (`JSON v2`, `Worker`, `Node .env`, `Stremio`), rethrew `DioExceptionType.cancel` cleanly on search cancellation, debounced AniList sync (`600ms`), pooled `pingAllSources()` (`4`), and re-enabled Android `checkReleaseBuilds = true` (`183/183` Flutter tests passing).

---

## [1.0.1] - 2026-12-07

### Added
- **Jikan Anime Trailer Fallback (`AniListJikanService`):** Resolves YouTube PV/trailer IDs from Jikan `/v4/anime/{malId}/videos` and `/v4/anime/{malId}` whenever AniList omits `trailer` metadata (plus `trailerKey` extraction on Jikan fallback search/top feeds).
- **True Landscape Trailer Fullscreen (`_FullscreenTrailerScreen`):** Added a dedicated landscape fullscreen trailer route (`DeviceOrientation.landscapeLeft`/`landscapeRight` + `SystemUiMode.immersiveSticky`, restoring `portraitUp` on dispose) and unobstructed top header controls (`Fullscreen`, `YouTube`, `Close`) with `&fs=0` in the embedded iframe.
- **Notification Poster Artwork (`PrisvaNotificationItem` & `NotificationsScreen`):** Persisted `posterUrl` on release reminders (including Firestore sync and v2 JSON backups) and wired all notification card variants (`_RichReleaseDropCard`, `_EpisodeDropCard`, `_CompactReadCard`, `_UpcomingReminderCard`) cleanly to `PrisvaArtworkSurface`.
- **Global Memory Leak Verification & Firebase Crashlytics:** Added `test/flutter_test_config.dart` (`leak_tracker_flutter_testing`) across the test suite and release-mode Crashlytics fatal error hooks in `PrisvaFirebaseService`.
- **Real Player & Device Controls (`MediaKitVideoPlayerEngine` & `PlayerDeviceController`):** Wired left/right vertical swipes to real app-window brightness (`screen_brightness`, auto-reset on exit) and hardware media volume (`flutter_volume_controller`), added horizontal drag timeline scrubbing, unlocked `200%` `libmpv` software volume boost (`volume-max=200`), wired live embedded/external audio & subtitle tracks (`_player.stream.tracks`, `SubtitleTrack.uri`), `audio-delay`/`sub-delay`, `libmpv` `sharpen`, real MKV `chapter-list` parsing, `15m`/`30m`/`End of Ep` sleep timer, in-player episode switching, and `PlayerPreferencesState` (`hwdec`, subtitle font/outline/background opacity, preferred languages).
- **Android Zero-Copy `content://` → `fd://` Bridge & Numeric Resume:** Added `com.prisva.prisva/media_fd` (`openContentFd` / `closeFd`) in `MainActivity.kt` so picked `content://` `.mkv` files play directly in `libmpv` without cache copying, added sidecar `.srt`/`.ass`/`.vtt` discovery in `LocalPlayerLauncher`, and persisted numeric `positionMs`/`durationMs` on `WatchHistoryEntry` for automatic resume on reopen.
- **External Source Engine & Sandboxed WebView Embeds:** Added `ExternalSourceResolver` (`JSON`, `JS`, `M3U8`) and `EmbedWebViewPlayer` (`webview_flutter` + `postMessage` bridge) with `110/110` tests passing.

### Changed & Refactored
- **Modular Codebase Architecture:** Decomposed all `>1,000`-line source files into cohesive `widgets/` and parser/mapper `part` files (`media_detail_screen.dart`, `settings_subscreens.dart`, `offline_screen.dart`, `adaptive_player_screen.dart`, `anilist_jikan_service.dart`, `prisva_firebase_service.dart`) and removed UI package imports from `lib/domain/` (`0` domain UI imports across `80` `lib/` files).
- **Strict Static Analysis & Formatting:** Enabled `strict-casts`, `strict-inference`, `strict-raw-types`, `avoid_print`, `prefer_single_quotes`, `unawaited_futures`, and `use_build_context_synchronously` in `analysis_options.yaml`, formatting all `94` Dart source and test files (`69/69` tests passing).

### Fixed
- **Trailer HUD Overlap:** Removed the floating `YouTube` badge that covered YouTube's built-in settings gear inside the portrait sheet and prevented two audio streams when opening fullscreen.
- **Empty Artwork Fallbacks:** Added backdrop fallbacks on Search Bento cards (`_GenreBentoGrid`) and `PosterGridTile` plus safe fallback metadata when opening trailers from Notifications.
- **Lifecycle & Disposal Leaks:** Fixed `GoRouter` (`ref.onDispose(router.dispose)`), `CurvedAnimation` allocations (`CurveTween` in `app_router.dart` and `splash_screen.dart`), and `AdaptivePlayerScreen` lifecycle background pause + playback progress flush.
- **R8 Release Minification (`proguard-rules.pro`):** Added Flutter deferred-components Play Core `-dontwarn` rules and `res/raw/keep.xml` so `flutter build apk --release` with `isMinifyEnabled = true` and `isShrinkResources = true` completes cleanly.

### Security
- **WebView Origin Allowlist (`InAppTrailerSheet`):** Added strict `NavigationDelegate.onNavigationRequest` host allowlisting (`com.prisva.cinema` and HTTPS YouTube embed hosts).
- **Android Hardening & Clean Git Hygiene:** Removed debug-keystore signing fallback on release builds (`build.gradle.kts`), added `network_security_config.xml` (`cleartextTrafficPermitted="false"`), enforced `android:allowBackup="false"`, untracked `lib.zip`, added least-privilege `permissions:` in `ci.yml`, and enabled `--obfuscate --split-debug-info=build/symbols` in `release-apk.yml`.

---

## [1.0.0] - 2026-12-06

### Added
- **Universal Flutter Architecture (`lib/`):** Clean Riverpod + `GoRouter` `StatefulShellRoute` app (`Home`, `Library`, `Offline`, `Sources`, plus pushed Detail, Person, Anime Character, Seiyuu, Search, Browse, Notifications, Sign-In, Settings, and Adaptive Landscape Player routes).
- **W3C-Inspired Liquid Glass Token Engine (`PrisvaTokens`):** 4 luxury non-blue color moods (`Liquid Platinum`, `Champagne Bronze`, `Obsidian Emerald`, `Velvet Crimson`) across Light Frost and Dark OLED modes with automated WCAG AA/AAA contrast checks.
- **Expandable Apple-Style Home Category Pill & Swimlanes (`HomeScreen`, `BrowseCatalogScreen`):**
  - Compact `All ⌄` glass pill smoothly expands into `[All | Movies | Series | Anime]` and collapses on selection.
  - Apple TV+ horizontal rails (`Trending Movies`, `Top TV Series`, `Airing & Trending Anime`, `Upcoming Releases`) with working **`See All ›`** routes (`/browse/:category`) featuring sticky sort chips (`Trending`, `Top Rated`, `Newest`, `Upcoming`).
- **Built-In ISP DNS-Poisoning Bypass (`DohResolver`, `PrisvaHttpOverrides`, `ResilientDioClient`):**
  - Resolves `api.themoviedb.org`, `image.tmdb.org`, and `api.jikan.moe` IPv4 records over Cloudflare DoH (`cloudflare-dns.com`) with Google DoH (`dns.google`) fallback while preserving full TLS 1.3 SNI & certificate verification.
- **Live AniList & TMDB Deep Integration:**
  - Live TMDB `trending/all/day`, `trending/tv/day`, `movie/upcoming`, `search/multi`, `discover`, credits, videos, season episodes, and person filmographies with `w1280` backdrop clarity and mapped TMDB genre IDs.
  - Zero-key AniList GraphQL integration (with Jikan fallback) for trending/search anime, watch order relations, recommendations, `Character` profiles, `Staff` (Seiyuu) dual-column role cards, and live simulcast episode countdowns.
- **Real-Time API Diagnostics (`MetadataKeysScreen`):** Live `Test All APIs` panel concurrently verifying TMDB REST, TMDB Image CDN (with DoH), AniList GraphQL, and Jikan fallback with real latency (`ms`), status, and sample fetched title.
- **Swipe-to-Delete Sources & Full Persistence (`SharedPreferences` + Android Keystore):**
  - Persistent Library statuses (`Watching`, `Planning`, `Completed`, `On Hold`, `Dropped`), chronological Watch History, user-configured `JSON`/`JS`/`M3U8` Sources (with swipe & trash deletion + drag reorder), picked Local Video files, and Release Reminders.
  - JSON library backup export & restore.
- **Dark-Locked Adaptive Landscape Video Player (`media_kit` + `PS1`–`PS8`):** Forces Dark Cinematic Liquid Glass HUD during playback regardless of app Light/Dark mode, paired with gesture brightness/volume/seek controls, `Skip OP (+85s)`, and 8 slide-over Liquid Glass side drawers.
- **Clean Named APK Output:** Gradle `afterEvaluate` hook exporting `Prisva-v<version>-debug.apk` / `Prisva-v<version>-release.apk` alongside Flutter's default build output.

### Fixed
- **Light Mode Contrast & Hero Scrims:** Replaced always-white hero foreground text (`#F5F5F7`) with canvas-adaptive ink tokens (`textPrimary` / `textSecondary`), tightened top/bottom hero gradient stops so middle artwork (`18%–62%`) stays clear, and darkened Light Frost glass contrast on Home & Media Detail screens.
- **Player Light Mode White-on-White HUD:** Locked `AdaptivePlayerScreen` & `PlayerSidePanel` to `Brightness.dark` tokens so controls remain readable over bright video frames.
- **Library Header Alignment & Poster Badge Collisions:** Removed greedy `Flexible` gap in `Library` & `Offline` headers and unified Library poster badges into a single non-overlapping corner pill + bottom `3.5px` progress bar.
- **Removed Runtime Demo Data Leaks:** Disabled mock seeding in production (`useDemoCatalogSeedProvider = false`), wired live Search Bento backdrop images & real genre discovery, and wired `ContinueCard` / episode rows to real `imageUrl` artwork.
- **Responsive Overflow (`320px @ 1.3x`):** Wrapped `GlassPillButton` labels cleanly with `FittedBox` + clamped chrome text scaling so compact detail action rows never overflow.
- **Search Debounce Timer Leak:** Replaced `Future.delayed` in `liveRemoteSearchProvider` with a `ref.onDispose`-cancelled `Timer` & `Completer`.

### Security
- Verified `ExposedKeys=0` across `lib/`, `test/`, `android/app/`, and docs.
- Verified Android manifest enforces `android:usesCleartextTraffic="false"`.
- Verified `PrisvaSecurityGuard` SSRF blocking, secret log redaction, cookie header removal, YouTube ID allowlisting, and 2 MB JSON response caps.
