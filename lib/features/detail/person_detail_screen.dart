import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';

/// Actor / Director Detail screen (`M1`) with bi-directional Filmography navigation.
class PersonDetailScreen extends ConsumerStatefulWidget {
  const PersonDetailScreen({super.key, required this.personId});

  final String personId;

  @override
  ConsumerState<PersonDetailScreen> createState() => _PersonDetailScreenState();
}

class _PersonDetailScreenState extends ConsumerState<PersonDetailScreen> {
  String _filter = 'All Works';
  bool _bioExpanded = false;

  static const _filters = ['All Works', 'In Library', 'Movies', 'TV Shows'];

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final asyncPerson = ref.watch(personDetailProvider(widget.personId));
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: PrisvaAsyncFadeSwitcher(
        child: KeyedSubtree(
          key: ValueKey<String>(
            asyncPerson.isLoading && !asyncPerson.hasValue
                ? 'person_loading'
                : (asyncPerson.hasError ? 'person_error' : 'person_data'),
          ),
          child: asyncPerson.when(
            loading: () => PrisvaPersonProfileSkeleton(
              onBack: () =>
                  context.canPop() ? context.pop() : context.go('/home'),
            ),
            error: (_, _) => SafeArea(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(tokens.gutterLg),
                  child: PrisvaStatusView(
                    icon: Icons.wifi_off_rounded,
                    showBrandEmblem: true,
                    title: 'Unable to load profile',
                    message: 'Check your internet connection or TMDB key and try again.',
                    primaryLabel: 'Try Again',
                    onPrimaryTap: () =>
                        ref.invalidate(personDetailProvider(widget.personId)),
                    secondaryLabel: 'Go Back',
                    secondaryIcon: Icons.arrow_back_rounded,
                    onSecondaryTap: () =>
                        context.canPop() ? context.pop() : context.go('/home'),
                  ),
                ),
              ),
            ),
            data: (person) {
              final libState = ref.watch(libraryControllerProvider);
              final enrichedWorks = person.filmography
                  .map(
                    (w) => PersonWork(
                      mediaId: w.mediaId,
                      title: w.title,
                      roleLabel: w.roleLabel,
                      year: w.year,
                      type: w.type,
                      posterUrl: w.posterUrl,
                      accentColors: w.accentColors,
                      inLibrary:
                          w.inLibrary ||
                          libState.findByMediaId(w.mediaId) != null,
                    ),
                  )
                  .toList();
              final works = enrichedWorks.where((w) {
                if (_filter == 'In Library') return w.inLibrary;
                if (_filter == 'Movies') return w.type == MediaType.movie;
                if (_filter == 'TV Shows') return w.type == MediaType.series;
                return true;
              }).toList();

              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        tokens.gutterLg,
                        topInset + tokens.gutterMd,
                        tokens.gutterLg,
                        tokens.gutterMd,
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              GlassCircleButton(
                                size: 44,
                                icon: CupertinoIcons.chevron_back,
                                semanticLabel: 'Back',
                                onTap: () => context.canPop()
                                    ? context.pop()
                                    : context.go('/home'),
                              ),
                              GlassCircleButton(
                                size: 44,
                                icon: CupertinoIcons.share,
                                semanticLabel: 'Share profile',
                                onTap: () {
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      SnackBar(
                                        behavior: SnackBarBehavior.floating,
                                        backgroundColor: tokens.surfaceElevated,
                                        content: Text(
                                          'Copied ${person.name} profile',
                                          style: tokens.metaLabel.copyWith(
                                            color: tokens.textPrimary,
                                          ),
                                        ),
                                      ),
                                    );
                                },
                              ),
                            ],
                          ),
                          SizedBox(height: tokens.gutterMd),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(
                              tokens.radiusSheet,
                            ),
                            child: SizedBox(
                              width: 112,
                              height: 112,
                              child: PrisvaArtworkSurface(
                                colors: MediaItem.defaultArtworkColors,
                                title: person.name,
                                imageUrl: person.imageUrl,
                                icon: Icons.person_outline_rounded,
                              ),
                            ),
                          ),
                          SizedBox(height: tokens.gutterMd),
                          Text(
                            person.name,
                            textAlign: TextAlign.center,
                            style: tokens.displayHero,
                          ),
                          SizedBox(height: tokens.gutterXs),
                          Text(
                            '${person.role} · ${person.department}',
                            style: tokens.metaLabel.copyWith(
                              color: tokens.accentPrimary,
                            ),
                          ),
                          if (person.birthInfo.isNotEmpty) ...[
                            SizedBox(height: tokens.gutterXs),
                            Text(
                              person.birthInfo,
                              textAlign: TextAlign.center,
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (person.bio.isNotEmpty)
                    SliverPadding(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.gutterLg,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: GestureDetector(
                          onTap: () =>
                              setState(() => _bioExpanded = !_bioExpanded),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                person.bio,
                                maxLines: _bioExpanded ? 12 : 3,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.bodyPrimary.copyWith(
                                  color: tokens.textSecondary,
                                ),
                              ),
                              SizedBox(height: tokens.gutterXs),
                              Text(
                                _bioExpanded ? 'Less' : 'More ›',
                                style: tokens.metaLabel.copyWith(
                                  color: tokens.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterLg,
                      tokens.gutterLg,
                      tokens.gutterMd,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          textScaler: PrisvaLayout.clampedChromeTextScaler(
                            context,
                          ),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _filters.map((f) {
                              final active = f == _filter;
                              return Padding(
                                padding: EdgeInsets.only(
                                  right: tokens.gutterSm,
                                ),
                                child: GestureDetector(
                                  onTap: () => setState(() => _filter = f),
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 36,
                                    ),
                                    padding: EdgeInsets.symmetric(
                                      horizontal: tokens.gutterMd,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? tokens.accentPrimary
                                          : tokens.surface,
                                      borderRadius: BorderRadius.circular(
                                        tokens.radiusPill,
                                      ),
                                      border: active
                                          ? null
                                          : Border.all(
                                              color: tokens.borderHairline,
                                            ),
                                    ),
                                    child: Text(
                                      f,
                                      style: tokens.metaLabel.copyWith(
                                        color: active
                                            ? tokens.onAccent
                                            : tokens.textPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      0,
                      tokens.gutterLg,
                      bottomInset + tokens.gutterXl,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final work = works[index];
                        return Padding(
                          padding: EdgeInsets.only(bottom: tokens.gutterSm),
                          child: PrisvaStaggerEntrance(
                            index: index,
                            child: _FilmographyRow(
                              work: work,
                              onTap: () =>
                                  context.push('/detail/${work.mediaId}'),
                            ),
                          ),
                        );
                      }, childCount: works.length),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _FilmographyRow extends StatelessWidget {
  const _FilmographyRow({required this.work, required this.onTap});

  final PersonWork work;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusCard),
        side: BorderSide(color: tokens.borderHairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(tokens.gutterMd),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radiusSm),
                child: SizedBox(
                  width: 44,
                  height: 66,
                  child: PrisvaArtworkSurface(
                    colors: work.accentColors,
                    title: work.title,
                    imageUrl: work.posterUrl,
                    icon: Icons.movie_outlined,
                  ),
                ),
              ),
              SizedBox(width: tokens.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      work.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.titleCard,
                    ),
                    Text(
                      work.roleLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.metaLabel.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: tokens.gutterSm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${work.year}', style: tokens.metaLabel),
                  if (work.inLibrary)
                    Text(
                      'In Library ✓',
                      style: tokens.badgeMicro.copyWith(color: tokens.success),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
