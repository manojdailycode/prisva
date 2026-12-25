<div align="center">

<img src="assets/media/prisva_icon.png" alt="Prisva App Icon" width="110" />

# Prisva — Universal Liquid Glass Media & Cinema Player

**An Apple-inspired iOS 26 Liquid Glass streaming tracker, AniList/TMDB discovery client, and local `.MKV` / `libmpv` Android cinema player — engineered with zero built-in piracy feeds and built-in ISP DNS-over-HTTPS resilience.**

<p>
  <img alt="Platform" src="https://img.shields.io/badge/Platform-Android-1C1C1E?style=for-the-badge&logo=android&logoColor=white" />
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.x_%2F_Dart_%5E3.14-2C2C2E?style=for-the-badge&logo=flutter&logoColor=white" />
  <img alt="State" src="https://img.shields.io/badge/State-Riverpod_%2B_GoRouter-7C5515?style=for-the-badge" />
  <img alt="Playback" src="https://img.shields.io/badge/Engine-media__kit_(libmpv)-047857?style=for-the-badge" />
  <img alt="Tests" src="https://img.shields.io/badge/Tests-177_Passing-C81E45?style=for-the-badge" />
</p>

<br/>

<img src="assets/media/prisva_hero_banner.png" alt="Prisva Liquid Glass Hero Banner" width="100%" />

</div>

---

## Why Prisva?

Prisva combines **Apple TV+ / Infuse 8 polish**, **zero-clutter anime & cinema tracking**, and **hardware-decoded `.MKV` playback** in one self-contained Android codebase:

* **Bring Your Own Keys & Sources:** Ships **zero hardcoded piracy feeds** and **zero bundled demo clutter** in production (`useDemoCatalogSeedProvider = false`). Add your own encrypted TMDB key, custom `JSON` / `JS` / `M3U8` sources, or local `.MKV` / `.MP4` device files.
* **Built-In ISP DoH Network Resilience (`DohResolver` + `PrisvaHttpOverrides`):** Automatically resolves `api.themoviedb.org`, `image.tmdb.org`, and `api.jikan.moe` IPv4 addresses via Cloudflare (`1.1.1.1`) & Google (`dns.google`) DNS-over-HTTPS while preserving strict TLS 1.3 SNI & hostname certificate verification.
* **True Dual-Theme Liquid Glass (`Light Frost` × `Dark OLED` × 8 Luxury Moods × 5 Design Presets):** Instant switching across *Liquid Platinum*, *Champagne Bronze*, *Obsidian Emerald*, *Velvet Crimson*, *Cyber Cyan*, *Royal Amethyst*, *Sunset Coral*, and *Electric Cobalt*, plus **Universal Custom Color Wheel** (`flex_color_picker` + `flex_seed_scheme` WCAG `>= 4.5:1` auto-balancing), OLED Pure Black (`#000000`), JSON theme import/export, and 5 UI styles (`Liquid Glass`, `OLED Cinema`, `Editorial Minimal`, `Material 3`, `Neon Depth`).
* **Minimal Crystal Glass Chrome & Interactive Dock (`PrisvaGlassActionCluster` + `LiquidDock`):** Unified transparent glass Notification + Profile header pills (dark ink in Light Mode, glowing rim in Dark Mode) and 5 customizable bottom navigation styles with full-width proportional layout and horizontal drag-to-switch gestures.
* **Dark-Locked Cinema Playback HUD:** Landscape playback forces obsidian dark glass (`Brightness.dark`) even when the rest of the app runs in Light Mode, preventing washed-out white-on-white controls over bright frames.

---

## Visual Showcase

### 1. Adaptive Dual-Theme UI (`Home`, `Browse Catalog`, `Library`, `Live API Diagnostics`)
<p align="center">
  <img src="assets/media/prisva_screens_showcase.png" alt="Prisva Dark OLED and Light Frost Screens" width="100%" />
</p>

### 2. Format-Adaptive Detail & Release Notifications (`Movies`, `Series`, `Anime`)
<p align="center">
  <img src="assets/media/prisva_detail_showcase.png" alt="Prisva Movie Detail, Anime Detail, and Notifications Center" width="100%" />
</p>

### 3. Dark-Locked Landscape Video Player HUD & `PS1`–`PS8` Side Drawers
<p align="center">
  <img src="assets/media/prisva_player_showcase.png" alt="Prisva Landscape Video Player HUD" width="100%" />
</p>

---

## Core Modules & Capabilities

| Screen / Module | Key Features |
| :--- | :--- |
| **Home (`HomeScreen`)** | Multi-slide Featured Hero carousel (`56%–62%` height, swipe/dots/auto-advance with pause cooldown, honest Play + Trailer CTAs), relocated `All \| Movies \| Series \| Anime` category bar above hero, top `PrisvaGlassActionCluster` crystal glass Notification/Profile pill, `Top 10` ranked `3:4` rail, `Spotlight` `16:9` trailer rail, personalized taste/language scoring, Watch History `Up Next`, and typed **`See All ›`**. |
| **Native Trailer Cinema Popup (`TrailerResolverService` & `InAppTrailerSheet`)** | Lazy TMDB `/videos` + AniList/Jikan PV resolution with `youtube_explode_dart` stream extraction into native `media_kit` playback (`youtube-nocookie` fallback), minimal cinema popup framing with video zoom (Fit/Fill) toggle, scrubber, mute toggle, fullscreen rotation, and background lifecycle pause. |
| **Browse Catalog (`BrowseCatalogScreen`)** | Responsive 2–4 column infinite-scrolling poster grid (`/browse/:category`) with search-within-category, `Trending` / `Top Rated` / `Newest` / `Upcoming` sort pills, and Genre, Language, Decade & Anime Season filters. |
| **Adaptive Detail Screens** | **Movies** (collection, tech bar, cast, similar titles), **TV Series** (season picker, released vs locked upcoming episodes), and **Anime** (`SUB \| DUB`, simulcast countdowns, Watch Order, AniList live Character & Seiyuu profiles, live recommendations). |
| **Release-Date Guard** | Compares release & episode air dates against `DateTime.now()` — hiding `Play` & `Download` on unreleased items and displaying `Notify Me · <Date>`, trailer playback, and saved reminders. |
| **Library & Offline Cinema** | Persistent `Watching` / `Planning` / `Completed` / `History` tracking (`SharedPreferences` + numeric `positionMs` resume), background HLS/MP4 downloads (`background_downloader`), zero-copy Android `content://` → `fd://` local `.MKV` / `.MP4` playback, and automatic sidecar `.srt`/`.ass`/`.vtt` discovery. |
| **Universal Player (`AdaptivePlayerScreen`)** | Dark-locked `media_kit` (`libmpv`) engine with live embedded audio/subtitle track switching, external `.SRT`/`.ASS` loading, `200%` volume boost (`volume-max=200`), audio/sub delay sync, `libmpv` sharpening, MKV chapter parsing, sleep timer, app-window brightness & hardware media volume swipes, horizontal scrub, plus sandboxed `EmbedWebViewPlayer` (`webview_flutter`) for HTML embeds. |
| **Sources, Cloud Sync & Live API Diagnostics** | Encrypted TMDB/AniList Keystore vaults (`KeystoreSecureVault`), optional HTTPS Worker proxy, swipe-to-delete + drag-reorder user `JSON`/`JS`/`M3U8` sources, coalesced Firebase Cloud Firestore sync with deletion tombstones & full local wipe on sign-out, and **Controller-Driven Live API Diagnostics** (`Test All APIs`) measuring TMDB, Image CDN, AniList, Kitsu, and Jikan latency. |
| **Universal Search** | Dynamic Mood & Genre Bento cards populated with real backdrop artwork and live TMDB `discover` + AniList genre filtering, debounced multi-search, and device file search. |

---

## Project Architecture (`lib/` — 102 Dart Files)

```text
prisva_app/
├── lib/
│   ├── main.dart                          # Installs PrisvaHttpOverrides (DoH), MediaKit & ProviderScope
│   ├── core/
│   │   ├── bootstrap/prewarm_service.dart # Non-blocking cold-boot pre-warm & first-launch gate
│   │   ├── config/feature_flags.dart      # Persistent incognito, auto-delete, & playback prefs
│   │   ├── firebase/prisva_firebase_service.dart # Chunked Firestore batches, tombstones & Crashlytics hooks
│   │   ├── layout/prisva_layout.dart      # Responsive poster column grid (2-5 cols) & chrome scaler
│   │   ├── network/
│   │   │   ├── doh_resolver.dart          # Cloudflare (1.1.1.1) -> Google DoH IPv4 cache + socket IP guard
│   │   │   └── resilient_dio_client.dart  # TLS SNI socket adapter, cookie strip, retries, 2MB JSON cap
│   │   ├── router/app_router.dart         # StatefulShellRoute (4 tabs) + slide routes (/browse, /detail, ...)
│   │   ├── security/
│   │   │   ├── prisva_security_guard.dart # SSRF CIDR block, secret redactor, YouTube allowlist, XSS strip
│   │   │   └── secure_vault_service.dart  # Encrypted Keystore vault (TMDB, AniList, download headers)
│   │   ├── theme/
│   │   │   ├── prisva_motion.dart         # Centralized duration/curve tokens + disableAnimations guard
│   │   │   ├── prisva_tokens.dart         # W3C ThemeExtension (Light/Dark x 8 moods x 5 design styles)
│   │   │   └── theme_controller.dart      # Custom colors, OLED black, 5 nav styles & saved theme JSON
│   │   └── widgets/                       # GlassSurface, PrisvaGlassActionCluster, LiquidDock, skeletons, cards
│   ├── data/
│   │   ├── metadata/
│   │   │   ├── tmdb_metadata_service.dart     # Live TMDB trending, TV, upcoming, discover, search, credits & videos
│   │   │   ├── anilist_jikan_service.dart     # Zero-key AniList GraphQL + Kitsu CDN + Jikan fallback
│   │   │   ├── trailer_resolver_service.dart  # Lazy trailer ID lookup + youtube_explode_dart extraction
│   │   │   ├── metadata_credentials_controller.dart # Vault-backed TMDB creds & controller-owned diagnostics
│   │   │   └── live_catalog_repository.dart   # Production demo-free aggregation & live detail resolution
│   │   └── sources/
│   │       └── external_source_resolver.dart  # Progressive JSON / JS / M3U8 stream resolver & ranking
│   └── features/
│       ├── onboarding/                    # Animated Prism SplashScreen & single-sheet WelcomeScreen
│       ├── home/                          # FeaturedHeroCarousel, HomeScreen & Infinite BrowseCatalogScreen
│       ├── personalization/               # Multi-language ContentPreferences & HomePersonalizationEngine
│       ├── search/                        # UniversalSearchScreen (live genre Bento & multi-search)
│       ├── detail/                        # MediaDetailScreen, PersonDetailScreen, AnimeCharacter/Seiyuu, Trailer
│       ├── notifications/                 # NotificationsScreen & ReleaseAlertsSignInSheet
│       ├── library/                       # Persistent Watching/Planning/Completed/History (positionMs) & JSON Backup
│       ├── offline/                       # Local Device Cinema (.mkv/.mp4 picker, sidecar subs) & Offline Queue
│       ├── player/                        # Dark-Locked AdaptivePlayerScreen (media_kit + WebView + Device Bridge) + PS1-PS8
│       └── sources_settings/              # Sources Hub (swipe-delete, reorder), Auth Sync & Live Diagnostics
├── test/                                  # 25 Dart test suites (flutter_test_config + 177 tests passing)
├── assets/
│   ├── icon/                              # App launcher foreground, background, iOS & monochrome icons
│   └── media/                             # README & documentation showcase PNGs
├── WORKFLOWS.md                           # Visual Mermaid engineering & security workflows
├── CHANGELOG.md                           # Standalone release ledger
└── android/                               # Kotlin Android host (usesCleartextTraffic="false", media_fd bridge, FileProvider)
```

---

## Tech Stack (`pubspec.yaml`)

* **State & Routing:** `flutter_riverpod` (`^2.6.1`), `go_router` (`^14.6.2`)
* **Networking & Caching:** `dio` (`^5.11.1`) + custom `DohResolver` & `PrisvaHttpOverrides`, `cached_network_image` (`^4.1.1`)
* **Security & Storage:** `flutter_secure_storage` (`^11.2.0`), `shared_preferences` (`^2.3.3`)
* **Playback, Controls & Device Files:** `media_kit` (`^1.2.6`), `media_kit_video` (`^2.0.1`), `media_kit_libs_video` (`^1.0.7`), `webview_flutter` (`^4.14.1`), `screen_brightness` (`^2.1.12`), `flutter_volume_controller` (`^2.0.2`), `background_downloader` (`^9.7.1`), `file_picker` (`^13.4.1`), `url_launcher` (`^6.3.3`)

---

## Quick Start & Build

```powershell
# 1. Install dependencies
flutter pub get

# 2. Static analysis & full test suite (0 issues, 177/177 tests passing)
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test

# 3. Build cleanly named APK (Obfuscated + R8 Shrunk)
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
# -> Outputs: build/app/outputs/flutter-apk/Prisva-v1.0.1-release.apk
```

### Live Metadata Setup (Inside App)
1. **Anime (`AniList` & `Jikan`):** Active immediately with **zero API key required**.
2. **Movies & Series (`TMDB`):** Open **Sources → Metadata & API Keys**, paste your personal TMDB v3/v4 key (saved inside Android Keystore), and tap **`Test All APIs`** to inspect live DoH latency and sample responses.

---

## Documentation Inside This Repo

* **[Engineering Workflows (`WORKFLOWS.md`)](WORKFLOWS.md)** — Detailed Mermaid diagrams for Cold Boot, DoH Resolution, Adaptive Light/Dark/Player HUD Theming, Release-Date Guards, Persistence & Security.
* **[Changelog (`CHANGELOG.md`)](CHANGELOG.md)** — Full v1.0.1 & v1.0.0 feature, bug-fix, and security hardening log.
