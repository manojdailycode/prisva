# Prisva — Engineering Workflows & System Architecture

> Self-contained engineering workflows for **`prisva_app`** covering **Cold Boot**, **ISP-Resilient Metadata Networking (DoH)**, **Adaptive Light/Dark Liquid Glass Theming**, **Release-Date Guards**, **Persistent Tracking & Sources**, and **Verification Pipelines**.

---

## 1. Cold-Boot Pre-Warm & Navigation Workflow

`SplashScreen` boots cleanly inside `canvas` (`#0B0B0C` / `#F4F4F6`) while `PrewarmService` runs asynchronously inside a bounded `1500ms` guard before routing straight to `/welcome` (first install only) or `/home`:

```mermaid
flowchart LR
    Boot["App Launch (lib/main.dart)"] --> Http["Install PrisvaHttpOverrides (DoH)"]
    Http --> Prefs["Load SharedPreferences & SecureVault"]
    Prefs --> Splash["SplashScreen + Prism Animation (<= 520ms)"]
    Splash --> Check{"kHasSeenOnboarding?"}
    Check -->|false| Welcome["WelcomeScreen (3-Row Overview + Theme Pill)"]
    Check -->|true| Shell["StatefulShellRoute (Home | Discover | Library | Downloads)"]
    Welcome --> Shell
    Shell --> Search["Detached Liquid Glass Search Circle (/search)"]
    Shell --> Browse["Category Browse Grid (/browse/:category)"]
    Shell --> Profile["Profile Header (`PrisvaGlassActionCluster` -> Account, Appearance, Sources, Privacy)"]
    Shell --> DragSwitch["Full-width `LiquidDock`: horizontal drag-to-switch + scroll minimize/restore"]
```

---

## 2. ISP-Resilient Metadata, Image CDN & Live Diagnostics Workflow

To overcome DNS sinkholing (e.g. ISPs resolving `api.themoviedb.org` to sinkhole IPs causing timeouts), **every HTTP call** (`Dio` JSON + `CachedNetworkImage`) routes through `DohResolver` while preserving strict TLS 1.3 SNI & certificate verification:

```mermaid
flowchart TD
    Caller["UI / LiveCatalogNotifier / CachedNetworkImage"] --> ProxyCheck{"Custom Cloudflare HTTPS Proxy set?"}
    ProxyCheck -->|Yes| ProxyReq["Send directly via HTTPS Proxy URL"]
    ProxyCheck -->|No| HostCheck{"Host in DohResolver?\napi.themoviedb.org / image.tmdb.org / api.jikan.moe"}
    HostCheck -->|Yes| DoH["Query cloudflare-dns.com -> dns.google fallback (15m cache)"]
    HostCheck -->|No| Direct["Standard OS DNS (graphql.anilist.co)"]
    DoH --> Socket["Socket.connect(resolvedIPv4, 443)"]
    Socket --> TLS["SecureSocket.secure(raw, host: realHostname)"]
    TLS --> Guard["PrisvaSecurityGuard (Secret Redaction + 2MB Cap + No Cookies)"]
    ProxyReq --> Guard
    Direct --> Guard
```

### Provider Priority Matrix
| Media Domain | Primary Live Provider | API Key Required? | Fallback / Notes |
| :--- | :--- | :--- | :--- |
| **Movies & TV Series** | TMDB REST v3/v4 (`api.themoviedb.org`) | User key (stored in Android Keystore) | Optional user Cloudflare Worker Proxy in Settings |
| **Anime (Trending, Search, Relations, Characters, Seiyuu)** | AniList GraphQL (`graphql.anilist.co`) | **No key needed** | Automatic fallback to Jikan (`api.jikan.moe`) for feeds |
| **Posters & Backdrops (`w500` / `w1280`)** | `image.tmdb.org` + AniList CDN | **No key needed** | Routed through `PrisvaHttpOverrides` DoH IPv4 stack |
| **Live Connection Audit** | Settings → `Test All APIs` | User key (for TMDB check) | Measures real HTTP status, DoH bypass state, latency (`ms`), & sample title |

---

## 3. Adaptive Liquid Glass Theme & Dark-Locked Player Pipeline

```mermaid
flowchart LR
    State["ThemeController (System | Light | Dark + 8 Luxury Moods + 5 Design Presets)"] --> Tokens["PrisvaTokens.resolve()"]
    Tokens --> AppShell["App Shell (Home, Library, Browse, Detail, Search, Offline, Sources)"]
    AppShell -->|Light Frost| LightRules["#F4F4F6 canvas, #1C1C1E ink, crystal clear header cluster, high-contrast frosted pills"]
    AppShell -->|Dark OLED| DarkRules["#0B0B0C / #000000 canvas, #F2F2F7 ink, obsidian glass rims"]
    AppShell --> PlayerLaunch["Launch AdaptivePlayerScreen"]
    PlayerLaunch --> ForceDark["Theme Override: Brightness.dark Forced Always"]
    ForceDark --> PlayerHUD["Dark Obsidian Liquid Glass HUD + PS1-PS8 Side Drawers"]
```

### Luxury Palette Matrix, Universal Color Engine & 5 Design Presets
* **8 Curated Moods:** `Liquid Platinum`, `Champagne Bronze`, `Obsidian Emerald`, `Velvet Crimson`, `Cyber Cyan`, `Royal Amethyst`, `Sunset Coral`, `Electric Cobalt`.
* **Universal Custom Color Studio:** Users can pick any custom color (`flex_color_picker`) for Primary Accent, Secondary Accent, Canvas, and Surface with `flex_seed_scheme` + WCAG `>= 4.5:1` contrast auto-balancing, **OLED True Black (`#000000`)**, **Poster Ambient Color Bleed**, and JSON theme Save/Export/Import.
* **5 Design Presets & 5 Bottom Nav Styles:** Switch between `Liquid Glass`, `OLED Cinema`, `Editorial Minimal`, `Material 3`, and `Neon Depth`, plus 5 bottom navigation bar layouts (`Liquid Pill`, `Docked Bar`, `Floating Dots`, `Material 3`, `Minimal Pill`), search placement, and hero/card density controls in **Appearance**.

---

## 4. Native Trailer Resolution & `media_kit` Playback Pipeline

* **`TrailerResolverService` (`lib/data/metadata/trailer_resolver_service.dart`):** Lazily resolves `youtubeId` via TMDB `/videos` (with `en-US` retry) or AniList/Jikan PV endpoints when Home/Browse cards lack `trailerKey`, then extracts direct playable streams via `youtube_explode_dart` for native `VideoPlayerEngine` (`media_kit`) playback with seekbar, mute/unmute, Fit/Fill video zoom toggle, and single-stream landscape fullscreen handoff.
* **DoH & Fallback Resilience:** YouTube/Googlevideo hosts route through `DohResolver`, falling back to `youtube-nocookie.com` embed or external YouTube search if stream extraction is restricted.

---

## 5. Release-Date Guard & Adaptive Format Workflow

Every `MediaItem` and `EpisodeItem` evaluates strictly against `DateTime.now()` before exposing playback controls:

```mermaid
flowchart TD
    Item["MediaItem / EpisodeItem"] --> DateCheck{"releaseDate > today\nOR episode airDate > today?"}
    DateCheck -->|Upcoming Movie| UpcomingMovie["Primary CTA: Notify Me + Release Badge (e.g. DEC 18)\nHide Play & Download · Enable Trailer"]
    DateCheck -->|Upcoming Series/Anime Ep| LockedEp["Show Locked Card + Airs Date + Bell Icon"]
    DateCheck -->|Released Movie| MovieUI["Play / Resume + Tech Strip + Franchise + Cast + Similar"]
    DateCheck -->|Released Series| SeriesUI["Resume + Season Dropdown + 16:9 Episodes + Cast"]
    DateCheck -->|Released Anime| AnimeUI["Watch Ep + SUB/DUB + Episodes | Watch Order | Details & Cast (Characters/Seiyuu)"]
```

---

## 6. Persistence, Cloud Sync, Sources & Security Boundaries

1. **Zero Built-In Demo / Piracy Feeds:** Production builds default `useDemoCatalogSeedProvider` to `false`. Users bring their own JSON / JS / M3U8 endpoints under **Profile -> Sources -> Add Source** (or toggle LAN mode for `192.168.x.x` self-hosted servers).
2. **Swipe & Manage Sources:** Swipe left/right cleanly deletes any source; **Manage Sources** supports drag reordering, switch toggling, pooled live latency ping (`4` concurrent workers), and trash delete.
3. **Home Presets:** Home row visibility is persisted through `ContentPreferencesController`. Balanced, Movie Night, Binge Series, Anime Fan, My Language First, and Minimal presets map to row-group toggles; Continue Watching stays enabled and first, capped at eight content rows with `6s` undo.
4. **Full Local Persistence, Cloud Tombstones & Sign-Out Wipe:**
   * `prisva_library_entries_v1` + `prisva_deleted_tombstones_v1`: Watching / Planning / Completed / On Hold / Dropped + progress & deletion tombstones (`450`-op chunked Firestore sync with `_inFlightSync` coalescing).
   * `prisva_watch_history_v1`: Chronological timeline + Home **Up Next** rail.
   * `prisva_user_sources_v1` & `prisva_recent_searches_v1`: Custom sources and non-incognito recent search history.
   * `prisva_offline_files_v1` & `prisva_notifications_v1`: Local files & release reminders (per-task download headers stay in encrypted `KeystoreSecureVault` under `prisva_dl_headers_<taskId>`).
   * `Export/Import .json`: Backups validate every imported item via `PrisvaSecurityGuard` and exclude all API/Auth secrets; `signOut()` / `deleteCloudAccount()` wipe user watchlist, history, sources, search recents, and AniList session cleanly.
5. **Hardened Security Guardrails (`PrisvaSecurityGuard` & `DohResolver`):**
   * Blocks SSRF targets (`127.0.0.1`, `localhost`, `169.254.169.254`, private CIDRs unless explicit LAN opt-in) on `getJson`, `postJson`, streams, and socket connects (`enforceSocketIpGuard: true`).
   * Strips sensitive headers (`Authorization`, `Cookie`, `Referer`, `X-Api-Key`, `X-Emby-Token`, `X-Plex-Token`) on cross-origin redirects and redacts them before logging.
   * Strips HTML tags, validates YouTube IDs against `^[A-Za-z0-9_-]{11}$`, and enforces `android:usesCleartextTraffic="false"` + `checkReleaseBuilds = true`.

---

## 7. Developer Verification & Release Pipeline

```powershell
# 1. Code Formatting & Strict Static Analysis (zero issues required)
dart format --output=none --set-exit-if-changed lib test
flutter analyze

# 2. Automated Test Suite with Global Leak Tracking (177/177 passing)
flutter test

# 3. Build Cleanly Named Obfuscated + R8-Shrunk Release APK
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
# -> outputs: build/app/outputs/flutter-apk/Prisva-v1.0.1-release.apk (plus split-ABI APKs)
```

---

## 8. Hybrid Playback, Real Device Controls & Offline `fd://` Pipeline

```mermaid
flowchart TD
    Launch["PlayerLaunchRequest (Stream / Local URI / initialPosition)"] --> CheckType{"Stream Format?"}
    CheckType -->|"format == embed"| WebView["EmbedWebViewPlayer (webview_flutter + postMessage bridge)"]
    CheckType -->|"Direct / Local"| ResolveUri["PlayerDeviceController.resolveLocalMediaUri()"]
    ResolveUri -->|"content:// on Android"| FdBridge["MainActivity media_fd -> openContentFd() -> fd://"]
    ResolveUri -->|"file:// or https://"| Mpv["MediaKitVideoPlayerEngine (libmpv)"]
    FdBridge --> Mpv
    Mpv --> Prefs["Apply hwdec, volume-max=200, sub-font/border/bg, preferred tracks"]
    Mpv --> Gestures["Left Drag: App Brightness | Right Drag: Media Volume | Horiz Drag: Seek"]
    Mpv --> Panels["PS1-PS8: Live Tracks, .SRT/.ASS Uri Load, Delays, Chapters, Episode Switch"]
    WebView --> Exit["PopScope / _exitPlayer(): Record positionMs, Reset Brightness, Release FD, Restore Portrait"]
    Mpv --> Exit
```

* **Brightness & Volume (`PlayerDeviceController`):** Left vertical drag updates app-window brightness (`screen_brightness`, reset on exit without needing `WRITE_SETTINGS`); right vertical drag adjusts hardware media volume (`flutter_volume_controller` with system popup hidden and hardware key listener synced); `Volume Boost` (`100%–200%`) uses `libmpv` `volume-max = 200`.
* **Live Tracks, Sync & Chapters (`MediaKitVideoPlayerEngine`):** Subscribes to `_player.stream.tracks` / `track` to render real embedded audio/subtitle tracks in `PS3`/`PS7`/`PS8`, applies `audio-delay`, `sub-delay`, `sharpen`, `video-aspect-override`, loads external `.SRT`/`.ASS`/`.VTT` via `SubtitleTrack.uri(...)`, and reads MKV `chapter-list`.
* **Numeric Resume & Offline Sidecars:** `WatchHistoryEntry` persists `positionMs` and `durationMs` so reopening local files or online titles seeks automatically to the saved timestamp; `LocalPlayerLauncher` also auto-discovers sidecar subtitle files alongside local/downloaded videos.

---

## 9. Loading, Offline & First-Play Recovery

* **Shape-matched loading:** Home keeps the full hero geometry while the catalog is pending and uses poster-rail skeletons; Browse uses poster-grid skeletons; Detail keeps its hero and action layout with a back control. Reduced-motion preferences are respected by avoiding shimmer loops.
* **Stale catalog recovery:** Refreshes retain the last successful catalog if a live refresh returns no titles or fails. Home keeps those titles visible and shows a retry banner; an empty initial catalog gets the full offline status and Downloads action.
* **First Play without a stream:** Detail launches a source guide instead of an empty player. It can open Profile → Sources, pick and play a local video through the shared `LocalPlayerLauncher`, or open the title’s trailer. An exact matching local file opens directly.
* **Library empty state:** Every empty segment includes an Explore Discover action.
* **Player buffering:** The buffering surface appears after 400ms; after 6s it offers the source/quality picker without interrupting playback.
