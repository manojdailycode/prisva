import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

/// Anime Character Detail (`M2`) with spoiler-safe reveal & Seiyuu loop.
class AnimeCharacterDetailScreen extends ConsumerStatefulWidget {
  const AnimeCharacterDetailScreen({super.key, required this.characterId});

  final String characterId;

  @override
  ConsumerState<AnimeCharacterDetailScreen> createState() =>
      _AnimeCharacterDetailScreenState();
}

class _AnimeCharacterDetailScreenState
    extends ConsumerState<AnimeCharacterDetailScreen> {
  bool _favorited = false;
  bool _revealSpoiler = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final asyncChar = ref.watch(characterDetailProvider(widget.characterId));
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: PrisvaAsyncFadeSwitcher(
        child: KeyedSubtree(
          key: ValueKey<String>(
            asyncChar.isLoading && !asyncChar.hasValue
                ? 'char_loading'
                : (asyncChar.hasError ? 'char_error' : 'char_data'),
          ),
          child: asyncChar.when(
            loading: () => PrisvaPersonProfileSkeleton(
              isPosterAvatar: true,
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
                    title: 'Character unavailable',
                    message: 'Check your internet connection and retry fetching from AniList.',
                    primaryLabel: 'Try Again',
                    onPrimaryTap: () => ref.invalidate(
                      characterDetailProvider(widget.characterId),
                    ),
                    secondaryLabel: 'Go Back',
                    secondaryIcon: Icons.arrow_back_rounded,
                    onSecondaryTap: () =>
                        context.canPop() ? context.pop() : context.go('/home'),
                  ),
                ),
              ),
            ),
            data: (character) => CustomScrollView(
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
                              icon: Icons.arrow_back_ios_new_rounded,
                              semanticLabel: 'Back',
                              onTap: () => context.canPop()
                                  ? context.pop()
                                  : context.go('/home'),
                            ),
                            GlassCircleButton(
                              size: 44,
                              icon: _favorited
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              semanticLabel: 'Favorite character',
                              iconColor: _favorited
                                  ? tokens.accentPrimary
                                  : tokens.textPrimary,
                              onTap: () =>
                                  setState(() => _favorited = !_favorited),
                            ),
                          ],
                        ),
                        SizedBox(height: tokens.gutterMd),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusSheet,
                          ),
                          child: SizedBox(
                            width: 120,
                            height: 170,
                            child: PrisvaArtworkSurface(
                              colors: MediaItem.defaultArtworkColors,
                              title: character.name,
                              imageUrl: character.imageUrl,
                              icon: Icons.auto_awesome_outlined,
                            ),
                          ),
                        ),
                        SizedBox(height: tokens.gutterMd),
                        Text(
                          character.name,
                          textAlign: TextAlign.center,
                          style: tokens.displayHero,
                        ),
                        if (character.nativeName.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            character.nativeName,
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                        SizedBox(height: tokens.gutterSm),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.gutterMd,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusPill,
                            ),
                            border: Border.all(color: tokens.borderHairline),
                          ),
                          child: Text(
                            '${character.roleLabel} · ★ ${character.favoritesCount}',
                            style: tokens.badgeMicro.copyWith(
                              color: tokens.accentPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.gutterLg,
                    tokens.gutterSm,
                    tokens.gutterLg,
                    bottomInset + tokens.gutterXl,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      Text('Biography', style: tokens.titleSection),
                      SizedBox(height: tokens.gutterSm),
                      Text(
                        character.bio,
                        style: tokens.bodyPrimary.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                      if (character.spoilerBio.isNotEmpty) ...[
                        SizedBox(height: tokens.gutterMd),
                        GestureDetector(
                          onTap: () =>
                              setState(() => _revealSpoiler = !_revealSpoiler),
                          child: Container(
                            padding: EdgeInsets.all(tokens.gutterMd),
                            decoration: BoxDecoration(
                              color: tokens.surface,
                              borderRadius: BorderRadius.circular(
                                tokens.radiusCard,
                              ),
                              border: Border.all(color: tokens.borderHairline),
                            ),
                            child: _revealSpoiler
                                ? Text(
                                    character.spoilerBio,
                                    style: tokens.bodyPrimary,
                                  )
                                : ImageFiltered(
                                    imageFilter: ImageFilter.blur(
                                      sigmaX: 4,
                                      sigmaY: 4,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.visibility_off_outlined,
                                          size: 18,
                                          color: tokens.warning,
                                        ),
                                        SizedBox(width: tokens.gutterSm),
                                        Expanded(
                                          child: Text(
                                            'Tap to Reveal Lore Spoiler',
                                            style: tokens.metaLabel.copyWith(
                                              color: tokens.warning,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                          ),
                        ),
                      ],
                      SizedBox(height: tokens.gutterXl),
                      Text('Voice Actors (Seiyuu)', style: tokens.titleSection),
                      SizedBox(height: tokens.gutterMd),
                      ...character.seiyuu.map(
                        (va) => Padding(
                          padding: EdgeInsets.only(bottom: tokens.gutterSm),
                          child: Material(
                            color: tokens.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                tokens.radiusCard,
                              ),
                              side: BorderSide(color: tokens.borderHairline),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => context.push('/seiyuu/${va.id}'),
                              child: Padding(
                                padding: EdgeInsets.all(tokens.gutterMd),
                                child: Row(
                                  children: [
                                    ClipOval(
                                      child: SizedBox(
                                        width: 48,
                                        height: 48,
                                        child: PrisvaArtworkSurface(
                                          colors:
                                              MediaItem.defaultArtworkColors,
                                          title: va.name,
                                          imageUrl: va.imageUrl,
                                          icon: Icons.mic_none_rounded,
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: tokens.gutterMd),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            va.name,
                                            style: tokens.titleCard,
                                          ),
                                          Text(
                                            va.language,
                                            style: tokens.metaLabel.copyWith(
                                              color: tokens.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: tokens.textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: tokens.gutterXl),
                      Text('Appearing In', style: tokens.titleSection),
                      SizedBox(height: tokens.gutterMd),
                      ...character.appearingIn.asMap().entries.map((entry) {
                        final work = entry.value;
                        return Padding(
                          padding: EdgeInsets.only(bottom: tokens.gutterSm),
                          child: PrisvaStaggerEntrance(
                            index: entry.key,
                            child: Material(
                              color: tokens.surface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusCard,
                                ),
                                side: BorderSide(color: tokens.borderHairline),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () =>
                                    context.push('/detail/${work.mediaId}'),
                                child: Padding(
                                  padding: EdgeInsets.all(tokens.gutterMd),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                          tokens.radiusSm,
                                        ),
                                        child: SizedBox(
                                          width: 44,
                                          height: 64,
                                          child: PrisvaArtworkSurface(
                                            colors: work.accentColors,
                                            title: work.title,
                                            imageUrl: work.posterUrl,
                                            memCacheWidth: 200,
                                            showVignette: false,
                                            icon: Icons.auto_awesome_outlined,
                                          ),
                                        ),
                                      ),
                                      SizedBox(width: tokens.gutterMd),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              work.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: tokens.titleCard,
                                            ),
                                            Text(
                                              '${work.roleLabel} · ${work.year}',
                                              style: tokens.metaLabel.copyWith(
                                                color: tokens.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        color: tokens.textSecondary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Anime Voice Actor / Seiyuu Detail (`M3`) with signature Character ↔ Anime split cards.
class VoiceActorDetailScreen extends ConsumerStatefulWidget {
  const VoiceActorDetailScreen({super.key, required this.voiceActorId});

  final String voiceActorId;

  @override
  ConsumerState<VoiceActorDetailScreen> createState() =>
      _VoiceActorDetailScreenState();
}

class _VoiceActorDetailScreenState
    extends ConsumerState<VoiceActorDetailScreen> {
  String _filter = 'Most Popular';

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final asyncVa = ref.watch(voiceActorDetailProvider(widget.voiceActorId));
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: PrisvaAsyncFadeSwitcher(
        child: KeyedSubtree(
          key: ValueKey<String>(
            asyncVa.isLoading && !asyncVa.hasValue
                ? 'va_loading'
                : (asyncVa.hasError ? 'va_error' : 'va_data'),
          ),
          child: asyncVa.when(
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
                    title: 'Voice actor unavailable',
                    message: 'Check your internet connection and retry fetching from AniList.',
                    primaryLabel: 'Try Again',
                    onPrimaryTap: () => ref.invalidate(
                      voiceActorDetailProvider(widget.voiceActorId),
                    ),
                    secondaryLabel: 'Go Back',
                    secondaryIcon: Icons.arrow_back_rounded,
                    onSecondaryTap: () =>
                        context.canPop() ? context.pop() : context.go('/home'),
                  ),
                ),
              ),
            ),
            data: (va) {
              final roles = List<SeiyuuRoleEntry>.from(va.roles);
              if (_filter == 'Main Roles Only') {
                roles.retainWhere(
                  (r) => r.characterRole.toUpperCase() == 'MAIN',
                );
              } else if (_filter == 'Chronological') {
                roles.sort((a, b) => a.year.compareTo(b.year));
              }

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
                          Align(
                            alignment: Alignment.centerLeft,
                            child: GlassCircleButton(
                              size: 44,
                              icon: Icons.arrow_back_ios_new_rounded,
                              semanticLabel: 'Back',
                              onTap: () => context.canPop()
                                  ? context.pop()
                                  : context.go('/home'),
                            ),
                          ),
                          SizedBox(height: tokens.gutterSm),
                          ClipOval(
                            child: SizedBox(
                              width: 96,
                              height: 96,
                              child: PrisvaArtworkSurface(
                                colors: MediaItem.defaultArtworkColors,
                                title: va.name,
                                imageUrl: va.imageUrl,
                                icon: Icons.mic_none_rounded,
                              ),
                            ),
                          ),
                          SizedBox(height: tokens.gutterMd),
                          Text(
                            va.name,
                            textAlign: TextAlign.center,
                            style: tokens.displayHero,
                          ),
                          Text(
                            '${va.nativeName} · ${va.roleCountLabel} · ${va.language}',
                            textAlign: TextAlign.center,
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                          SizedBox(height: tokens.gutterMd),
                          Text(
                            va.bio,
                            style: tokens.bodyPrimary.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: tokens.gutterLg),
                    sliver: SliverToBoxAdapter(
                      child: Wrap(
                        spacing: tokens.gutterSm,
                        runSpacing: tokens.gutterSm,
                        children:
                            [
                              'Most Popular',
                              'Chronological',
                              'Main Roles Only',
                            ].map((label) {
                              final active = _filter == label;
                              return ChoiceChip(
                                label: Text(label),
                                selected: active,
                                selectedColor: tokens.accentPrimary,
                                labelStyle: tokens.metaLabel.copyWith(
                                  color: active
                                      ? tokens.onAccent
                                      : tokens.textPrimary,
                                ),
                                onSelected: (_) =>
                                    setState(() => _filter = label),
                              );
                            }).toList(),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterLg,
                      tokens.gutterLg,
                      bottomInset + tokens.gutterXl,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final role = roles[index];
                        return Padding(
                          padding: EdgeInsets.only(bottom: tokens.gutterMd),
                          child: PrisvaStaggerEntrance(
                            index: index,
                            child: _SeiyuuSplitCard(role: role),
                          ),
                        );
                      }, childCount: roles.length),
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

class _SeiyuuSplitCard extends StatelessWidget {
  const _SeiyuuSplitCard({required this.role});

  final SeiyuuRoleEntry role;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusSheet),
        side: BorderSide(color: tokens.borderHairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(tokens.gutterMd),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => context.push('/character/${role.characterId}'),
                child: Row(
                  children: [
                    ClipOval(
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: PrisvaArtworkSurface(
                          colors: MediaItem.defaultArtworkColors,
                          title: role.characterName,
                          imageUrl: role.characterImageUrl,
                          showVignette: false,
                          icon: Icons.person_outline_rounded,
                        ),
                      ),
                    ),
                    SizedBox(width: tokens.gutterSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            role.characterName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.titleCard,
                          ),
                          Text(
                            role.characterRole,
                            style: tokens.badgeMicro.copyWith(
                              color: tokens.accentPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              width: 1,
              height: 36,
              color: tokens.borderHairline,
              margin: EdgeInsets.symmetric(horizontal: tokens.gutterSm),
            ),
            Expanded(
              child: InkWell(
                onTap: () => context.push('/detail/${role.animeId}'),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            role.animeTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: tokens.titleCard,
                          ),
                          Text(
                            '${role.year}',
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: tokens.gutterSm),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                      child: SizedBox(
                        width: 28,
                        height: 40,
                        child: PrisvaArtworkSurface(
                          colors: MediaItem.defaultArtworkColors,
                          title: role.animeTitle,
                          imageUrl: role.animePosterUrl,
                          showVignette: false,
                          icon: Icons.auto_awesome_outlined,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
