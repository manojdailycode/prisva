# Prisva Flutter App — Changelog

All notable changes to **Prisva** (`prisva_app`) are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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
