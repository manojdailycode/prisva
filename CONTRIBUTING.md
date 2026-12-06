# Contributing to Prisva

Thank you for helping improve **Prisva Cinema**!

## Development Setup

1. **Fork & Clone** the repository:
   ```bash
   git clone https://github.com/<your-username>/<repo-name>.git
   cd prisva_app
   flutter pub get
   ```
2. **Firebase (Optional for Local Work):**
   - Core playback, AniList/Jikan metadata, Search, Offline files, and JSON Backup run without any Firebase credentials.
   - To test Firebase Auth & Cloud Firestore locally, create your own Firebase project, register `com.prisva.cinema` with your debug SHA-1, and place your downloaded `google-services.json` at `android/app/google-services.json` (gitignored).
3. **Update Open-Source Repo Links (if forking for release):**
   - Update `githubOwner` and `githubRepo` in `lib/core/config/app_release_config.dart` and `website/index.html`.
4. **Verify Before Opening a PR:**
   ```bash
   flutter analyze
   flutter test
   ```

## Guidelines

- Follow clean feature separation (`core/`, `domain/`, `data/`, `features/`).
- Preserve all Liquid Glass tokens (`PrisvaTokens`) and ensure zero layout overflow at 1.0x and 1.3x system font scales.
- Never commit `google-services.json`, `.env`, `key.properties`, `*.keystore`, or personal emails/API keys.
- All contributions are licensed under **GNU GPL v3.0** (`LICENSE`).
