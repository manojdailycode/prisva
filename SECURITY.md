# Security Policy

## Supported Versions

| Version | Supported |
| :--- | :--- |
| 1.x (`main` / latest release) | Yes |

## Security & Privacy Guarantees

- **On-Device Secrets:** User-supplied TMDB API keys and optional AniList OAuth tokens are stored encrypted in Android Keystore via `flutter_secure_storage` and are **never** included in `.json` exports or uploaded to public endpoints.
- **Owner-Isolated Cloud Sync:** Firebase Firestore access is locked to `request.auth.uid == userId` via `firestore.rules` with strict schema/type validation and a root deny-all fallback.
- **No Trackers / No Analytics SDKs:** Prisva includes zero third-party ad networks or telemetry trackers.
- **Network Guardrails:** All external metadata/source/update URLs pass strict validation (`https://` required for remote hosts; cloud metadata IPs blocked; local HTTP LAN access requires explicit per-source opt-in).

## Reporting a Vulnerability

Please **do not** open a public issue for security vulnerabilities.
Instead, use **GitHub Private Vulnerability Reporting** (`Security -> Advisories -> Report a vulnerability`) or email `mavillamanoj@gmail.com` so issues can be patched and released responsibly before disclosure.
