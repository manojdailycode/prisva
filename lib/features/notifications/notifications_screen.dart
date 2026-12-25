import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/in_app_trailer_sheet.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/notifications/release_alerts_sign_in_sheet.dart';

/// Notifications Inbox screen aligned with `notifications_inbox_liquid_platinum/code.html`.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final state = ref.watch(notificationsControllerProvider);
    final controller = ref.read(notificationsControllerProvider.notifier);
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    final catalog =
        ref.watch(liveCatalogProvider).valueOrNull ??
        (useDemoSeed
            ? ref.watch(mockCatalogRepositoryProvider).fetchCatalog()
            : const <MediaItem>[]);
    final libraryEntries = ref.watch(libraryControllerProvider).entries;
    final mediaById = <String, MediaItem>{
      for (final e in libraryEntries) e.mediaId: e.item,
      for (final m in catalog) m.id: m,
    };
    String? resolveArtwork(
      PrisvaNotificationItem item, {
      bool preferBackdrop = false,
    }) {
      final matched = mediaById[item.mediaId];
      if (preferBackdrop) {
        return matched?.backdropUrl ?? matched?.posterUrl ?? item.posterUrl;
      }
      return matched?.posterUrl ?? matched?.backdropUrl ?? item.posterUrl;
    }

    final ambientBottom = MediaQuery.paddingOf(context).bottom;

    final visible = state.filteredItems();
    final unreadItems = visible.where((i) => i.isUnread).toList();
    final readItems = visible
        .where(
          (i) => !i.isUnread && i.category != NotificationCategory.upcoming,
        )
        .toList();
    final upcomingItems = visible
        .where((i) => i.category == NotificationCategory.upcoming)
        .toList();

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: Column(
        children: [
          _NotificationsHeader(
            unreadCount: state.unreadCount,
            selectedFilter: state.filter,
            onBack: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/home');
              }
            },
            onMarkAllRead: controller.markAllRead,
            onOpenSettings: () => context.go('/sources'),
            onFilterChanged: controller.setFilter,
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                if (visible.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: EdgeInsets.all(tokens.gutterLg),
                      child: Center(
                        child: GlassContainer(
                          padding: EdgeInsets.all(tokens.gutterXl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.bell,
                                size: 36,
                                color: tokens.accentPrimary,
                              ),
                              SizedBox(height: tokens.gutterMd),
                              Text('All caught up', style: tokens.titleSection),
                              SizedBox(height: tokens.gutterXs),
                              Text(
                                'Release drops and upcoming title reminders will appear here.',
                                textAlign: TextAlign.center,
                                style: tokens.metaLabel.copyWith(
                                  color: tokens.textSecondary,
                                ),
                              ),
                              SizedBox(height: tokens.gutterLg),
                              GlassPillButton(
                                label: 'Explore Trending',
                                icon: CupertinoIcons.compass,
                                isPrimary: true,
                                onTap: () => context.go('/discover'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterLg,
                      tokens.gutterLg,
                      ambientBottom + tokens.gutterXl,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        if (unreadItems.isNotEmpty) ...[
                          Text('Today (Unread)', style: tokens.titleSection),
                          SizedBox(height: tokens.gutterMd),
                          ...unreadItems.map(
                            (item) => Padding(
                              padding: EdgeInsets.only(bottom: tokens.gutterMd),
                              child:
                                  item.category == NotificationCategory.releases
                                  ? _RichReleaseDropCard(
                                      item: item,
                                      imageUrl: resolveArtwork(
                                        item,
                                        preferBackdrop: true,
                                      ),
                                      onPrimaryTap: () {
                                        controller.markRead(item.id);
                                        context.push('/detail/${item.mediaId}');
                                      },
                                      onTrailerTap: () {
                                        controller.markRead(item.id);
                                        final matched =
                                            mediaById[item.mediaId] ??
                                            MediaItem(
                                              id: item.mediaId,
                                              title: item.title,
                                              type: MediaType.movie,
                                              year: DateTime.now().year,
                                              rating: 0,
                                              genres: const [],
                                              qualityBadge: 'HD',
                                              durationLabel: 'Preview',
                                              accentColors: item.accentColors,
                                              posterUrl: item.posterUrl,
                                              backdropUrl: item.posterUrl,
                                            );
                                        showInAppTrailerSheet(
                                          context,
                                          item: matched,
                                          onWatchFull: () => context.push(
                                            '/detail/${item.mediaId}',
                                          ),
                                        );
                                      },
                                    )
                                  : _EpisodeDropCard(
                                      item: item,
                                      imageUrl: resolveArtwork(item),
                                      onPlayTap: () {
                                        controller.markRead(item.id);
                                        context.push('/detail/${item.mediaId}');
                                      },
                                    ),
                            ),
                          ),
                          SizedBox(height: tokens.gutterMd),
                        ],
                        if (readItems.isNotEmpty) ...[
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'This Week (Read)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.titleSection,
                                ),
                              ),
                              Icon(
                                Icons.swipe_left_rounded,
                                size: 14,
                                color: tokens.textSecondary,
                              ),
                              SizedBox(width: tokens.gutterXs),
                              Text(
                                'Swipe to dismiss',
                                style: tokens.badgeMicro.copyWith(
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: tokens.gutterMd),
                          ...readItems.map(
                            (item) => Padding(
                              padding: EdgeInsets.only(bottom: tokens.gutterMd),
                              child: Dismissible(
                                key: ValueKey('dismiss-${item.id}'),
                                direction: DismissDirection.endToStart,
                                onDismissed: (_) => controller.dismiss(item.id),
                                background: Container(
                                  alignment: Alignment.centerRight,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: tokens.gutterLg,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.danger.withValues(
                                      alpha: 0.18,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      tokens.radiusSheet,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.delete_outline_rounded,
                                    color: tokens.danger,
                                  ),
                                ),
                                child: _CompactReadCard(
                                  item: item,
                                  imageUrl: resolveArtwork(
                                    item,
                                    preferBackdrop: true,
                                  ),
                                  onTap: () =>
                                      context.push('/detail/${item.mediaId}'),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: tokens.gutterMd),
                        ],
                        if (upcomingItems.isNotEmpty) ...[
                          Text(
                            'Upcoming Reminders',
                            style: tokens.titleSection,
                          ),
                          SizedBox(height: tokens.gutterMd),
                          ...upcomingItems.map((item) {
                            final matchedMedia = mediaById[item.mediaId];
                            final subtitleText =
                                matchedMedia != null &&
                                    matchedMedia.isUpcoming()
                                ? 'Releases ${matchedMedia.formattedReleaseBadge()} (In ${matchedMedia.daysUntilRelease()} days)'
                                : item.subtitle;

                            return Padding(
                              padding: EdgeInsets.only(bottom: tokens.gutterMd),
                              child: _UpcomingReminderCard(
                                item: item,
                                imageUrl: resolveArtwork(item),
                                subtitleText: subtitleText,
                                onToggle: () async {
                                  if (!item.isReminderActive &&
                                      !state.cloudAlertsSignedIn &&
                                      matchedMedia != null) {
                                    await showReleaseAlertsSignInSheet(
                                      context,
                                      item: matchedMedia,
                                    );
                                  } else {
                                    if (!item.isReminderActive) {
                                      await ref
                                          .read(prisvaPermissionServiceProvider)
                                          .ensurePermission(
                                            context,
                                            PrisvaPermissionScope.notifications,
                                            optionalFeature: true,
                                          );
                                      ref.invalidate(permissionsStatusProvider);
                                    }
                                    controller.toggleReminderItem(item.id);
                                  }
                                },
                              ),
                            );
                          }),
                        ],
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationsHeader extends StatelessWidget {
  const _NotificationsHeader({
    required this.unreadCount,
    required this.selectedFilter,
    required this.onBack,
    required this.onMarkAllRead,
    required this.onOpenSettings,
    required this.onFilterChanged,
  });

  final int unreadCount;
  final NotificationFilter selectedFilter;
  final VoidCallback onBack;
  final VoidCallback onMarkAllRead;
  final VoidCallback onOpenSettings;
  final ValueChanged<NotificationFilter> onFilterChanged;

  static const _filters = [
    (filter: NotificationFilter.all, label: 'All'),
    (filter: NotificationFilter.releases, label: 'Releases'),
    (filter: NotificationFilter.episodes, label: 'Episodes'),
    (filter: NotificationFilter.upcoming, label: 'Upcoming'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final topInset = MediaQuery.paddingOf(context).top;

    return Container(
      decoration: BoxDecoration(
        color: tokens.canvas,
        border: Border(bottom: BorderSide(color: tokens.borderHairline)),
      ),
      padding: EdgeInsets.fromLTRB(
        tokens.gutterLg,
        topInset + tokens.gutterMd,
        tokens.gutterLg,
        tokens.gutterMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: PrisvaLayout.clampedChromeTextScaler(context),
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap: onBack,
                  child: GlassContainer(
                    borderRadius: BorderRadius.circular(tokens.radiusPill),
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.gutterMd,
                      vertical: tokens.gutterSm,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 28),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chevron_left_rounded,
                            size: 18,
                            color: tokens.textPrimary,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            'Home',
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(width: tokens.gutterSm),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      onTap: onMarkAllRead,
                      child: GlassContainer(
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.gutterMd,
                          vertical: tokens.gutterSm,
                        ),
                        child: Text(
                          'Mark All Read',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.metaLabel.copyWith(
                            color: tokens.accentPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: tokens.gutterXs),
                GlassCircleButton(
                  size: 40,
                  icon: Icons.settings_outlined,
                  semanticLabel: 'Notification preferences',
                  onTap: onOpenSettings,
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterMd),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  'Notifications',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.displayHero,
                ),
              ),
              SizedBox(width: tokens.gutterSm),
              Text(
                '$unreadCount Unread',
                style: tokens.badgeMicro.copyWith(
                  color: unreadCount > 0
                      ? tokens.accentPrimary
                      : tokens.textSecondary,
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.gutterMd),
          MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: PrisvaLayout.clampedChromeTextScaler(context),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _filters.map((f) {
                  final active = f.filter == selectedFilter;
                  return Padding(
                    padding: EdgeInsets.only(right: tokens.gutterSm),
                    child: GestureDetector(
                      onTap: () => onFilterChanged(f.filter),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        constraints: const BoxConstraints(minHeight: 36),
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.gutterLg,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: active ? tokens.accentPrimary : tokens.surface,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                          border: active
                              ? null
                              : Border.all(color: tokens.borderHairline),
                        ),
                        child: Text(
                          f.label,
                          maxLines: 1,
                          softWrap: false,
                          style: tokens.metaLabel.copyWith(
                            fontWeight: FontWeight.w600,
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
        ],
      ),
    );
  }
}

class _RichReleaseDropCard extends StatelessWidget {
  const _RichReleaseDropCard({
    required this.item,
    this.imageUrl,
    required this.onPrimaryTap,
    required this.onTrailerTap,
  });

  final PrisvaNotificationItem item;
  final String? imageUrl;
  final VoidCallback onPrimaryTap;
  final VoidCallback onTrailerTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusSheet),
        border: Border.all(color: tokens.borderHairline),
      ),
      padding: EdgeInsets.all(tokens.gutterMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusCard),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PrisvaArtworkSurface(
                    colors: item.accentColors,
                    title: item.title,
                    imageUrl: imageUrl,
                    icon: Icons.local_movies_outlined,
                  ),
                  Positioned(
                    top: tokens.gutterSm,
                    left: tokens.gutterSm,
                    right: tokens.gutterSm,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.gutterSm + 2,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.scrimTop,
                              borderRadius: BorderRadius.circular(
                                tokens.radiusPill,
                              ),
                              border: Border.all(
                                color: tokens.success.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: tokens.success,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    item.timeLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tokens.badgeMicro.copyWith(
                                      color: tokens.success,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (item.isUnread) ...[
                          SizedBox(width: tokens.gutterXs),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: tokens.accentPrimary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: tokens.gutterMd),
          Text(item.title, style: tokens.titleCard),
          SizedBox(height: tokens.gutterXs),
          Text(
            item.subtitle,
            style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
          ),
          SizedBox(height: tokens.gutterMd),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: GlassPillButton(
                  label: item.actionLabel,
                  icon: Icons.play_arrow_rounded,
                  isPrimary: true,
                  minHeight: 44,
                  horizontalPadding: 12,
                  onTap: onPrimaryTap,
                ),
              ),
              if (item.hasTrailer) ...[
                SizedBox(width: tokens.gutterSm),
                Expanded(
                  flex: 2,
                  child: GlassPillButton(
                    label: 'Trailer',
                    icon: Icons.smart_display_outlined,
                    minHeight: 44,
                    horizontalPadding: 10,
                    onTap: onTrailerTap,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _EpisodeDropCard extends StatelessWidget {
  const _EpisodeDropCard({
    required this.item,
    this.imageUrl,
    required this.onPlayTap,
  });

  final PrisvaNotificationItem item;
  final String? imageUrl;
  final VoidCallback onPlayTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusSheet),
        border: Border.all(color: tokens.borderHairline),
      ),
      padding: EdgeInsets.all(tokens.gutterMd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusCard),
            child: SizedBox(
              width: 64,
              height: 96,
              child: PrisvaArtworkSurface(
                colors: item.accentColors,
                title: item.title,
                imageUrl: imageUrl,
                memCacheWidth: 240,
                showVignette: false,
                icon: Icons.auto_awesome_outlined,
              ),
            ),
          ),
          SizedBox(width: tokens.gutterMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.title, style: tokens.titleCard),
                          const SizedBox(height: 2),
                          Text(
                            item.timeLabel,
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (item.isUnread)
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          color: tokens.accentPrimary,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                SizedBox(height: tokens.gutterSm),
                GlassPillButton(
                  label: item.actionLabel,
                  icon: Icons.play_arrow_rounded,
                  isPrimary: true,
                  minHeight: 40,
                  horizontalPadding: 14,
                  onTap: onPlayTap,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactReadCard extends StatelessWidget {
  const _CompactReadCard({
    required this.item,
    this.imageUrl,
    required this.onTap,
  });

  final PrisvaNotificationItem item;
  final String? imageUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surfaceLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusSheet),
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
                  width: 80,
                  height: 48,
                  child: PrisvaArtworkSurface(
                    colors: item.accentColors,
                    title: item.title,
                    imageUrl: imageUrl,
                    memCacheWidth: 280,
                    showVignette: false,
                    icon: Icons.tv_rounded,
                  ),
                ),
              ),
              SizedBox(width: tokens.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title, style: tokens.titleCard),
                    Text(
                      item.subtitle,
                      style: tokens.metaLabel.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: tokens.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpcomingReminderCard extends StatelessWidget {
  const _UpcomingReminderCard({
    required this.item,
    this.imageUrl,
    required this.subtitleText,
    required this.onToggle,
  });

  final PrisvaNotificationItem item;
  final String? imageUrl;
  final String subtitleText;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final active = item.isReminderActive;

    return Container(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusSheet),
        border: Border.all(color: tokens.borderHairline),
      ),
      padding: EdgeInsets.all(tokens.gutterMd),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusSm),
            child: SizedBox(
              width: 48,
              height: 64,
              child: PrisvaArtworkSurface(
                colors: item.accentColors,
                title: item.title,
                imageUrl: imageUrl,
                memCacheWidth: 220,
                showVignette: false,
                icon: Icons.event_outlined,
              ),
            ),
          ),
          SizedBox(width: tokens.gutterMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: tokens.titleCard),
                const SizedBox(height: 2),
                Text(
                  subtitleText,
                  style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.gutterSm),
          Semantics(
            toggled: active,
            button: true,
            label: 'Toggle release reminder for ${item.title}',
            child: GestureDetector(
              onTap: onToggle,
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.gutterMd,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: active
                      ? tokens.accentPrimary.withValues(alpha: 0.16)
                      : tokens.surfaceElevated,
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  border: Border.all(
                    color: active
                        ? tokens.accentPrimary.withValues(alpha: 0.45)
                        : tokens.borderHairline,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      active
                          ? Icons.notifications_active_rounded
                          : Icons.notifications_off_outlined,
                      size: 16,
                      color: active
                          ? tokens.accentPrimary
                          : tokens.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      active ? 'On' : 'Off',
                      style: tokens.badgeMicro.copyWith(
                        color: active
                            ? tokens.accentPrimary
                            : tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
