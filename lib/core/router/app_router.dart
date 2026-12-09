import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/widgets/floating_glass_nav_bar.dart';
import 'package:prisva_app/domain/entities/home_section_config.dart';
import 'package:prisva_app/features/detail/anime_character_seiyuu_screens.dart';
import 'package:prisva_app/features/detail/collection_detail_screen.dart';
import 'package:prisva_app/features/detail/media_detail_screen.dart';
import 'package:prisva_app/features/detail/person_detail_screen.dart';
import 'package:prisva_app/features/home/browse_catalog_screen.dart';
import 'package:prisva_app/features/home/home_screen.dart';
import 'package:prisva_app/features/library/library_screen.dart';
import 'package:prisva_app/features/notifications/notifications_screen.dart';
import 'package:prisva_app/features/offline/offline_screen.dart';
import 'package:prisva_app/features/onboarding/splash_screen.dart';
import 'package:prisva_app/features/onboarding/welcome_screen.dart';
import 'package:prisva_app/features/search/universal_search_screen.dart';
import 'package:prisva_app/features/sources_settings/about_update_screen.dart';
import 'package:prisva_app/features/sources_settings/auth_sync_screens.dart';
import 'package:prisva_app/features/sources_settings/settings_subscreens.dart';
import 'package:prisva_app/features/sources_settings/sources_settings_screen.dart';

Page<void> _appleSlidePage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/splash',
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/browse/:category',
        pageBuilder: (context, state) {
          final category = state.pathParameters['category'] ?? 'all';
          final qp = state.uri.queryParameters;
          BrowseQueryConfig? query = state.extra is BrowseQueryConfig
              ? state.extra as BrowseQueryConfig
              : null;
          if (query == null && qp.isNotEmpty) {
            BrowseSortMode? sortOverride;
            final sortName = qp['sort'];
            if (sortName != null) {
              for (final m in BrowseSortMode.values) {
                if (m.name == sortName) {
                  sortOverride = m;
                  break;
                }
              }
            }
            query = BrowseQueryConfig.fromSlug(
              category,
              titleOverride: qp['title'],
              sectionId: qp['section'],
              languageCode: qp['lang'],
              genre: qp['genre'],
              sortOverride: sortOverride,
              animeSeason: qp['season'],
              animeYear: int.tryParse(qp['year'] ?? ''),
              seedMediaId: qp['seedId'],
            );
          }
          return _appleSlidePage(
            state,
            BrowseCatalogScreen(category: category, initialQuery: query),
          );
        },
      ),
      GoRoute(
        path: '/search',
        pageBuilder: (context, state) =>
            _appleSlidePage(state, const UniversalSearchScreen()),
      ),
      GoRoute(
        path: '/notifications',
        pageBuilder: (context, state) =>
            _appleSlidePage(state, const NotificationsScreen()),
      ),
      GoRoute(
        path: '/detail/:id',
        pageBuilder: (context, state) => _appleSlidePage(
          state,
          MediaDetailScreen(mediaId: state.pathParameters['id'] ?? 'dune-2'),
        ),
      ),
      GoRoute(
        path: '/collection/:id',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          return _appleSlidePage(
            state,
            CollectionDetailScreen(collectionId: id),
          );
        },
      ),
      GoRoute(
        path: '/person/:id',
        pageBuilder: (context, state) => _appleSlidePage(
          state,
          PersonDetailScreen(
            personId: state.pathParameters['id'] ?? 'p-villeneuve',
          ),
        ),
      ),
      GoRoute(
        path: '/character/:id',
        pageBuilder: (context, state) => _appleSlidePage(
          state,
          AnimeCharacterDetailScreen(
            characterId: state.pathParameters['id'] ?? 'char-frieren',
          ),
        ),
      ),
      GoRoute(
        path: '/seiyuu/:id',
        pageBuilder: (context, state) => _appleSlidePage(
          state,
          VoiceActorDetailScreen(
            voiceActorId: state.pathParameters['id'] ?? 'va-tanezaki',
          ),
        ),
      ),
      GoRoute(
        path: '/signin',
        pageBuilder: (context, state) =>
            _appleSlidePage(state, const SignInScreen()),
      ),
      GoRoute(
        path: '/account-sync',
        pageBuilder: (context, state) =>
            _appleSlidePage(state, const AccountCloudSyncScreen()),
      ),
      GoRoute(
        path: '/settings/appearance',
        pageBuilder: (context, state) =>
            _appleSlidePage(state, const AppearanceScreen()),
      ),
      GoRoute(
        path: '/settings/player',
        pageBuilder: (context, state) =>
            _appleSlidePage(state, const PlayerSubtitlesSettingsScreen()),
      ),
      GoRoute(
        path: '/settings/content-preferences',
        pageBuilder: (context, state) =>
            _appleSlidePage(state, const ContentPreferencesScreen()),
      ),
      GoRoute(
        path: '/settings/metadata',
        pageBuilder: (context, state) =>
            _appleSlidePage(state, const MetadataKeysScreen()),
      ),
      GoRoute(
        path: '/settings/privacy',
        pageBuilder: (context, state) =>
            _appleSlidePage(state, const PrivacyStorageScreen()),
      ),
      GoRoute(
        path: '/settings/sources',
        pageBuilder: (context, state) =>
            _appleSlidePage(state, const ManageAllSourcesScreen()),
      ),
      GoRoute(
        path: '/settings/sources/:id',
        pageBuilder: (context, state) => _appleSlidePage(
          state,
          SourceDetailInspectorScreen(
            sourceId: state.pathParameters['id'] ?? '',
          ),
        ),
      ),
      GoRoute(
        path: '/settings/about',
        pageBuilder: (context, state) =>
            _appleSlidePage(state, const AboutPrisvaScreen()),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _PrisvaShellScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                builder: (context, state) => const LibraryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/offline',
                builder: (context, state) => const OfflineScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/sources',
                builder: (context, state) => const SourcesSettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _PrisvaShellScaffold extends StatelessWidget {
  const _PrisvaShellScaffold({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: navigationShell,
      bottomNavigationBar: FloatingGlassNavBar(
        currentIndex: navigationShell.currentIndex,
        onTabSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        onSearchTap: () => context.push('/search'),
      ),
    );
  }
}
