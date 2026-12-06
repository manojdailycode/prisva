/// Central open-source metadata, GitHub repository slugs, and release endpoints.
///
/// Replace [githubOwner] and [githubRepo] with your published GitHub slug before
/// tagging a release so in-app updates, source links, and website CTAs point
/// directly to your repository.
class AppReleaseConfig {
  AppReleaseConfig._();

  static const String appName = 'Prisva Cinema';
  static const String appVersion = '1.0.0';
  static const int buildNumber = 1;
  static const String packageId = 'com.prisva.cinema';
  static const String licenseName = 'GNU GPL v3.0';

  static const String githubOwner = 'manojdailycode';
  static const String githubRepo = 'prisva';

  static String get githubRepoUrl =>
      'https://github.com/$githubOwner/$githubRepo';

  static String get releasesPageUrl => '$githubRepoUrl/releases';

  static String get issuesUrl => '$githubRepoUrl/issues';

  static String get licenseUrl => '$githubRepoUrl/blob/main/LICENSE';

  static String get websiteUrl => 'https://$githubOwner.github.io/$githubRepo/';

  static String get latestReleaseApiUrl =>
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';
}
