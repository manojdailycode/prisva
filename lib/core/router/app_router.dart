import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_surface.dart';
import 'package:prisva_app/core/widgets/liquid_dock.dart';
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
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.disableAnimationsOf(context)) {
        return child;
      }
      const iosCurve = Cubic(0.22, 1.0, 0.36, 1.0);
      final slideIn = CurvedAnimation(parent: animation, curve: iosCurve);
      final fadeIn = CurvedAnimation(
        parent: animation,
        curve: const Interval(0.0, 0.42, curve: Curves.easeOut),
      );
      final parallaxOut = CurvedAnimation(
        parent: secondaryAnimation,
        curve: iosCurve,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: Offset.zero,
          end: const Offset(-0.04, 0),
        ).animate(parallaxOut),
        child: FadeTransition(
          opacity: fadeIn,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.11, 0),
              end: Offset.zero,
            ).animate(slideIn),
            child: child,
          ),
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
        path: '/sources',
        builder: (context, state) => const SourcesSettingsScreen(),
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
          MediaDetailScreen(
            mediaId: state.pathParameters['id'] ?? 'dune-2',
            heroTag: state.uri.queryParameters['heroTag'],
          ),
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
                path: '/discover',
                builder: (context, state) => BrowseCatalogScreen(
                  category: 'all',
                  initialQuery: BrowseQueryConfig.fromSlug(
                    'all',
                    titleOverride: 'Discover',
                  ),
                  isRootDestination: true,
                ),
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
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _PrisvaShellScaffold extends ConsumerWidget {
  const _PrisvaShellScaffold({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  bool _onScroll(ScrollNotification notification, WidgetRef ref) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical ||
        notification is! ScrollUpdateNotification) {
      return false;
    }
    final controller = ref.read(dockMinimizedProvider.notifier);
    final delta = notification.scrollDelta ?? 0;
    if (notification.metrics.pixels <= 32) {
      if (controller.state) controller.state = false;
    } else if (delta > 14 && !controller.state) {
      controller.state = true;
    } else if (delta < -14 && controller.state) {
      controller.state = false;
    }
    return false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (notification) => _onScroll(notification, ref),
            child: _ShellBranchFade(
              branchIndex: navigationShell.currentIndex,
              child: navigationShell,
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Consumer(
              builder: (context, ref, _) {
                final minimized = ref.watch(dockMinimizedProvider);
                final bottomNavStyle = ref.watch(
                  themeControllerProvider.select((s) => s.bottomNavStyle),
                );
                final navScrollBehavior = ref.watch(
                  themeControllerProvider.select((s) => s.navScrollBehavior),
                );
                final hideScrim =
                    (navScrollBehavior == PrisvaNavScrollBehavior.hide &&
                        minimized) ||
                    bottomNavStyle == PrisvaBottomNavStyle.classicDocked ||
                    bottomNavStyle == PrisvaBottomNavStyle.m3Expressive;
                if (hideScrim) return const SizedBox.shrink();
                return GlassBottomScrim(height: bottomInset + 150);
              },
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Consumer(
              builder: (context, ref, _) {
                final minimized = ref.watch(dockMinimizedProvider);
                return LiquidDock(
                  items: kDefaultDockItems,
                  currentIndex: navigationShell.currentIndex,
                  minimized: minimized,
                  onRestore: () =>
                      ref.read(dockMinimizedProvider.notifier).state = false,
                  onMinimize: () =>
                      ref.read(dockMinimizedProvider.notifier).state = true,
                  onSelected: (index) {
                    ref.read(dockMinimizedProvider.notifier).state = false;
                    navigationShell.goBranch(
                      index,
                      initialLocation: index == navigationShell.currentIndex,
                    );
                  },
                  onSearch: () => context.push('/search'),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Gives top-level bottom-nav tab switches a light 150ms fade-settle while
/// preserving IndexedStack state and skipping animation under reduced motion.
class _ShellBranchFade extends StatefulWidget {
  const _ShellBranchFade({required this.branchIndex, required this.child});

  final int branchIndex;
  final Widget child;

  @override
  State<_ShellBranchFade> createState() => _ShellBranchFadeState();
}

class _ShellBranchFadeState extends State<_ShellBranchFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
      value: 1.0,
    );
    _opacity = Tween<double>(begin: 0.78, end: 1.0).animate(_controller);
  }

  @override
  void didUpdateWidget(covariant _ShellBranchFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.branchIndex != widget.branchIndex) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(opacity: _opacity, child: widget.child);
  }
}
