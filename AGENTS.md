# Prisva (`prisva_app`) — AI Agent Architecture, Diagnostics & Testing Map

> **Purpose:** Gives AI coding & QA agents an exact "X-Ray Map" of routes (`102` `lib/` files, `25` `test/` suites), state controllers, semantic test IDs, structured logger tags, and non-negotiable invariants.

---

## 1. Routes (`lib/core/router/app_router.dart`)
- **Shell Tabs (`StatefulShellRoute.indexedStack`):**
  - Branch `0`: `/home` (`HomeScreen`)
  - Branch `1`: `/discover` (`BrowseCatalogScreen`, `isRootDestination: true`)
  - Branch `2`: `/library` (`LibraryScreen`)
  - Branch `3`: `/offline` (`OfflineScreen`)
- **Pushed Routes:**
  - `/splash`, `/welcome`
  - `/search` (`UniversalSearchScreen`)
  - `/notifications` (`NotificationsScreen`)
  - `/browse/:category` (`BrowseCatalogScreen`)
  - `/detail/:id?heroTag=...` (`MediaDetailScreen`)
  - `/collection/:id`, `/person/:id`, `/character/:id`, `/seiyuu/:id`
  - `/sources` (`SourcesSettingsScreen`), `/signin`, `/account-sync`
  - `/settings/appearance`, `/settings/player`, `/settings/content-preferences`, `/settings/metadata`, `/settings/privacy`, `/settings/sources`, `/settings/sources/:id`, `/settings/about`

---

## 2. Core State Providers (Riverpod)
- `themeControllerProvider` (`lib/core/theme/theme_controller.dart`) — ThemeMode, 8 `PrisvaMood`s, 5 `PrisvaDesignStyle`s, custom ARGB color slots, OLED black, 5 `PrisvaBottomNavStyle`s, tab order/visibility, hero/card sizes, blur/3D toggles.
- `prisva_motion.dart` (`lib/core/theme/prisva_motion.dart`) — Centralized durations/curves with `MediaQuery.disableAnimationsOf` guard (`resolveDuration`).
- `metadataCredentialsProvider` (`lib/data/metadata/metadata_credentials_controller.dart`) — Encrypted TMDB Keystore vault (`KeystoreSecureVault`), proxy normalization, and controller-owned `runDiagnostics` (`MetadataDiagnosticResult`).
- `liveCatalogProvider` / `mediaDetailProvider` (`lib/data/metadata/live_catalog_repository.dart`) — Live TMDB + AniList/Jikan catalog & detail bundles (`useDemoCatalogSeedProvider` defaults `false` in prod).
- `trailerResolverProvider` (`lib/data/metadata/trailer_resolver_service.dart`) — Lazy `/videos` + AniList/Jikan PV + `youtube_explode_dart` stream extractor.
- `videoPlayerEngineFactoryProvider` (`lib/features/player/video_player_engine.dart`) — Injects `MediaKitVideoPlayerEngine` in prod and `FakeVideoPlayerEngine` in headless tests.
- `libraryControllerProvider` (`prisva_deleted_tombstones_v1`, `clearAllLocalUserData()`), `offlineControllerProvider` (`SecureVault` per-task header vault), `sourcesControllerProvider` (pooled pings), `accountSessionProvider` (coalesced `syncNow()` & full local wipe on `signOut()`/`deleteCloudAccount()`), `universalSearchControllerProvider` (`prisva_recent_searches_v1`, incognito-aware), `notificationsControllerProvider`, `contentPreferencesProvider`.

---

## 3. Structured Diagnostics & Error Logging (`lib/core/logging/prisva_logger.dart`)
- Format: `[HH:mm:ss.mmm] [Prisva][INFO|ERROR][<Tag>] <redacted message>`
- Common tags: `Main`, `Bootstrap`, `TMDB`, `AniList`, `Kitsu`, `Jikan`, `Trailer`, `Player`, `Sources`, `Library`, `Offline`, `Notify`, `Auth`, `Theme`, `Personalize`, `Permissions`, `Vault`, `Net`.
- View/refresh/copy/clear last logs in-app: **Profile -> Metadata & API Keys -> Runtime Logs (Refresh / Copy / Clear)**.
- All secrets (`api_key`, `token`, `Bearer`, `Cookie`, `X-Emby-Token`, `X-Plex-Token`) are redacted via `PrisvaSecurityGuard.redactSecrets`.

---

## 4. Key Semantic Labels for Automation (`Maestro` / `Patrol` / `flutter test`)
- Bottom Nav Tabs: `nav_tab_home`, `nav_tab_discover`, `nav_tab_library`, `nav_tab_downloads`, `Universal search`
- Hero Controls: Horizontal swipe drag + pagination dots + auto-advance (no side chevron overlays), `Watch trailer`, `Release notifications`, `In My List` / `Add to My List`
- Trailer Sheet: `Play trailer`, `Pause trailer`, `Mute`, `Unmute`, `Fullscreen landscape trailer`, `Exit fullscreen trailer`, `Watch in YouTube`, `Close trailer`
- Detail Screen: `Back`, `More options`, `Library status`, `Download`

---

## 5. Non-Negotiable Rules
1. Never import `package:media_kit` directly inside UI widgets — always go through `VideoPlayerEngine`.
2. Never place `BackdropFilter` inside scrolling `ListView` / `GridView` items — keep glass strictly on `GlassSurface` floating chrome (`blurSigma <= 24.0`).
3. Every release date and episode air date must be checked against `DateTime.now()` (`MediaItem.isUpcoming()` hides `Play` and `Download`).
4. Keep network diagnostic/fetch logic in controllers/repositories (never direct HTTP calls inside UI widgets), and guard async navigations/backups against double-taps (`_isLaunchingPlayer`, `_backupBusy`).
5. Run `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`, and `flutter test` (`183` tests with `leak_tracker`) after every change.
