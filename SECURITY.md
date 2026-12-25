# Security Policy

## Supported Versions

| Version | Supported |
| :--- | :--- |
| 1.x (`main` / latest release) | Yes |

## Security & Privacy Guarantees

- **On-Device Secrets:** User-supplied TMDB API keys, optional AniList OAuth tokens, and sensitive per-task download request headers (`prisva_dl_headers_<taskId>`) are stored encrypted in Android Keystore via `flutter_secure_storage` (`KeystoreSecureVault` includes corruption auto-recovery), and are **never** included in `.json` exports or uploaded to public endpoints. Keystore entries for finished/canceled downloads are deleted automatically, and `signOut` / `deleteCloudAccount` wipe local user watchlist, history, sources, recent searches, and AniList credentials cleanly.
- **Owner-Isolated Cloud Sync & Tombstones:** Firebase Firestore access is locked to `request.auth.uid == userId` via `firestore.rules` with strict schema/type validation and a root deny-all fallback. Firestore writes chunk cleanly in batches of `450` operations, concurrent `syncNow()` runs coalesce, and deletion tombstones (`prisva_deleted_tombstones_v1`) prevent removed entries from resurrecting during cross-device merges.
- **No Trackers / No Analytics SDKs:** Prisva includes zero third-party ad networks or telemetry trackers.
- **Unified Network & Media URL Guardrails:** All external metadata endpoints (`getJson`, `postJson`), stream mirrors, HLS `.m3u8` playlists/segments, subtitles, downloads, and backup-imported sources/entries enforce public `https://` by default. `DohResolver` resolves allowlisted hosts over HTTPS (`Uri.https`) with socket IP verification (`enforceSocketIpGuard: true`). Special-use IPv4/IPv6 ranges (`127.0.0.0/8`, `169.254.0.0/16`, CGNAT, `::1`, `fe80::/10`, `::ffff:0:0/96`, obfuscated numeric IPs) and private LAN addresses (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, `fc00::/7`, `.local`) are rejected unless `Allow Local LAN` is explicitly enabled for that specific source (and metadata/loopback hosts remain blocked even when LAN is enabled).
- **Redirect, DNS & Size Protections:** Automatic HTTP redirects are disabled in `ResilientDioClient` and `LoopbackHeaderProxy`; each `3xx` hop validates destination URLs and DNS-resolved IP addresses, strips sensitive headers (`Authorization`, `Cookie`, `Referer`, `X-Api-Key`, `X-Emby-Token`, `X-Plex-Token`) on cross-origin redirects, and enforces early `Content-Length` + streamed 2 MB byte limits mid-stream.
- **WebView & FileProvider Containment:** Embed and trailer WebViews validate both main-frame and non-media subframe navigations using PSL-aware registrable-domain checks (`embed_webview_player.dart` enforces strict origin checks) and validate `event.origin` / `event.source` on `postMessage` bridges. Android `FileProvider` is restricted to `files/downloads/` and `cache/file_picker/` with canonical path checks, external video URI validation, and an `openContentFds` cap (`16`) in `MainActivity.kt`.
- **Supply-Chain, Build & Log Hardening:** GitHub Actions workflows pin third-party actions to full commit SHAs with job-isolated least-privilege tokens, `android/app/build.gradle.kts` keeps `checkReleaseBuilds = true`, and `PrisvaSecurityGuard.redactSecrets` redacts query parameters, `X-Emby-Token`/`X-Plex-Token` headers, auth headers, cookies, and JWTs before logging.

## Reporting a Vulnerability

Please **do not** open a public issue for security vulnerabilities.
Instead, use **GitHub Private Vulnerability Reporting** (`Security -> Advisories -> Report a vulnerability`) or email `mavillamanoj@gmail.com` so issues can be patched and released responsibly before disclosure.
