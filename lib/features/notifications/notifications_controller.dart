import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Color;

import 'package:prisva_app/core/firebase/prisva_firebase_service.dart';
import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

enum NotificationFilter { all, releases, episodes, upcoming }

@immutable
class NotificationsState {
  const NotificationsState({
    required this.items,
    required this.filter,
    required this.cloudAlertsSignedIn,
  });

  final List<PrisvaNotificationItem> items;
  final NotificationFilter filter;
  final bool cloudAlertsSignedIn;

  int get unreadCount => items.where((item) => item.isUnread).length;

  bool isReminded(String mediaId) {
    return items.any(
      (item) =>
          item.mediaId == mediaId &&
          item.category == NotificationCategory.upcoming &&
          item.isReminderActive,
    );
  }

  List<PrisvaNotificationItem> filteredItems() {
    switch (filter) {
      case NotificationFilter.all:
        return items;
      case NotificationFilter.releases:
        return items
            .where((i) => i.category == NotificationCategory.releases)
            .toList();
      case NotificationFilter.episodes:
        return items
            .where((i) => i.category == NotificationCategory.episodes)
            .toList();
      case NotificationFilter.upcoming:
        return items
            .where((i) => i.category == NotificationCategory.upcoming)
            .toList();
    }
  }

  NotificationsState copyWith({
    List<PrisvaNotificationItem>? items,
    NotificationFilter? filter,
    bool? cloudAlertsSignedIn,
  }) {
    return NotificationsState(
      items: items ?? this.items,
      filter: filter ?? this.filter,
      cloudAlertsSignedIn: cloudAlertsSignedIn ?? this.cloudAlertsSignedIn,
    );
  }
}

/// Manages release inbox items, unread counters, and per-title reminders.
class NotificationsController extends Notifier<NotificationsState> {
  static const _cloudAlertsKey = 'prisva_cloud_alerts_signed_in';
  static const _itemsKey = 'prisva_notifications_v1';

  @override
  NotificationsState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    if (!useDemoSeed) {
      return NotificationsState(
        items: _decodeItems(prefs.getString(_itemsKey)),
        filter: NotificationFilter.all,
        cloudAlertsSignedIn: prefs.getBool(_cloudAlertsKey) ?? false,
      );
    }
    final repo = ref.watch(mockCatalogRepositoryProvider);
    return NotificationsState(
      items: repo.fetchNotifications(),
      filter: NotificationFilter.all,
      cloudAlertsSignedIn: prefs.getBool(_cloudAlertsKey) ?? false,
    );
  }

  void _persist(List<PrisvaNotificationItem> list) {
    if (ref.read(useDemoCatalogSeedProvider)) return;
    ref
        .read(sharedPreferencesProvider)
        .setString(
          _itemsKey,
          jsonEncode(
            list
                .map(
                  (n) => {
                    'id': n.id,
                    'mediaId': n.mediaId,
                    'title': n.title,
                    'subtitle': n.subtitle,
                    'timeLabel': n.timeLabel,
                    'isUnread': n.isUnread,
                    'isReleasedNow': n.isReleasedNow,
                    'category': n.category.name,
                    'actionLabel': n.actionLabel,
                    'hasTrailer': n.hasTrailer,
                    'isReminderActive': n.isReminderActive,
                    if (n.posterUrl != null && n.posterUrl!.isNotEmpty)
                      'posterUrl': n.posterUrl,
                    'updatedAtMs': n.updatedAtMs,
                  },
                )
                .toList(),
          ),
        );
  }

  static List<PrisvaNotificationItem> _decodeItems(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(
            (m) => PrisvaNotificationItem(
              id: (m['id'] ?? '').toString(),
              mediaId: (m['mediaId'] ?? '').toString(),
              title: (m['title'] ?? '').toString(),
              subtitle: (m['subtitle'] ?? '').toString(),
              timeLabel: (m['timeLabel'] ?? '').toString(),
              isUnread: (m['isUnread'] as bool?) ?? false,
              isReleasedNow: (m['isReleasedNow'] as bool?) ?? false,
              category: NotificationCategory.values.firstWhere(
                (c) => c.name == m['category']?.toString(),
                orElse: () => NotificationCategory.releases,
              ),
              actionLabel: (m['actionLabel'] ?? 'Watch').toString(),
              hasTrailer: (m['hasTrailer'] as bool?) ?? false,
              isReminderActive: (m['isReminderActive'] as bool?) ?? true,
              posterUrl: (m['posterUrl'] as String?)?.trim().isNotEmpty == true
                  ? (m['posterUrl'] as String).trim()
                  : null,
              accentColors: const [Color(0xFF202B38), Color(0xFF101319)],
              updatedAtMs: (m['updatedAtMs'] as num?)?.toInt() ?? 0,
            ),
          )
          .where((n) => n.id.isNotEmpty && n.mediaId.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void setFilter(NotificationFilter filter) {
    state = state.copyWith(filter: filter);
  }

  void markAllRead() {
    final next = state.items
        .map((item) => item.copyWith(isUnread: false))
        .toList();
    state = state.copyWith(items: next);
    _persist(next);
    PrisvaLogger.log('Notify', 'Marked all notifications as read');
  }

  void markRead(String notificationId) {
    final next = state.items
        .map(
          (item) =>
              item.id == notificationId ? item.copyWith(isUnread: false) : item,
        )
        .toList();
    state = state.copyWith(items: next);
    _persist(next);
  }

  void dismiss(String notificationId) {
    final next = state.items
        .where((item) => item.id != notificationId)
        .toList();
    state = state.copyWith(items: next);
    _persist(next);
    if (_shouldSyncAlerts()) {
      unawaited(
        ref.read(firebaseSyncServiceProvider).deleteAlert(notificationId),
      );
    }
    PrisvaLogger.log('Notify', 'Dismissed notification $notificationId');
  }

  Future<void> enableReminder(
    MediaItem item, {
    required bool withCloudSync,
  }) async {
    if (withCloudSync) {
      state = state.copyWith(cloudAlertsSignedIn: true);
      await ref.read(sharedPreferencesProvider).setBool(_cloudAlertsKey, true);
    }

    final existingIdx = state.items.indexWhere(
      (n) =>
          n.mediaId == item.id && n.category == NotificationCategory.upcoming,
    );

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final updated = List<PrisvaNotificationItem>.from(state.items);
    late final PrisvaNotificationItem savedAlert;
    final resolvedPoster = item.posterUrl ?? item.backdropUrl;
    if (existingIdx >= 0) {
      savedAlert = updated[existingIdx].copyWith(
        isReminderActive: true,
        posterUrl: resolvedPoster,
        subtitle:
            'Releases ${item.formattedReleaseBadge()} (${withCloudSync ? 'Cloud Sync' : 'Device Only'})',
        updatedAtMs: nowMs,
      );
      updated[existingIdx] = savedAlert;
    } else {
      savedAlert = PrisvaNotificationItem(
        id: 'rem-${item.id}',
        mediaId: item.id,
        title: item.title,
        subtitle:
            'Releases ${item.formattedReleaseBadge()} (${withCloudSync ? 'Cloud Sync' : 'Device Only'})',
        timeLabel: item.formattedReleaseBadge(),
        isUnread: false,
        isReleasedNow: false,
        category: NotificationCategory.upcoming,
        actionLabel: 'Reminder',
        isReminderActive: true,
        posterUrl: resolvedPoster,
        accentColors: item.accentColors,
        updatedAtMs: nowMs,
      );
      updated.add(savedAlert);
    }

    state = state.copyWith(items: updated);
    _persist(updated);
    if (withCloudSync && _shouldSyncAlerts()) {
      unawaited(ref.read(firebaseSyncServiceProvider).upsertAlert(savedAlert));
    }
    PrisvaLogger.log(
      'Notify',
      'Enabled ${withCloudSync ? "cloud" : "local"} alert for ${item.title}',
    );
  }

  void toggleReminderItem(String notificationId) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = state.items
        .map(
          (item) => item.id == notificationId
              ? item.copyWith(
                  isReminderActive: !item.isReminderActive,
                  updatedAtMs: nowMs,
                )
              : item,
        )
        .toList();
    state = state.copyWith(items: next);
    _persist(next);
    final updated = next.where((i) => i.id == notificationId).firstOrNull;
    if (updated != null && _shouldSyncAlerts()) {
      unawaited(ref.read(firebaseSyncServiceProvider).upsertAlert(updated));
    }
  }

  Future<void> setCloudAlertsSignedIn(bool signedIn) async {
    state = state.copyWith(cloudAlertsSignedIn: signedIn);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(_cloudAlertsKey, signedIn);
  }

  Future<void> clearAllUserAlerts() async {
    state = const NotificationsState(
      items: [],
      filter: NotificationFilter.all,
      cloudAlertsSignedIn: false,
    );
    if (!ref.read(useDemoCatalogSeedProvider)) {
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.remove(_itemsKey);
      await prefs.setBool(_cloudAlertsKey, false);
    }
  }

  void applyCloudAlerts(List<PrisvaNotificationItem> cloudAlerts) {
    if (cloudAlerts.isEmpty) return;
    final mergedById = <String, PrisvaNotificationItem>{
      for (final item in state.items) item.id: item,
      for (final alert in cloudAlerts) alert.id: alert,
    };
    final merged = mergedById.values.toList();
    state = state.copyWith(items: merged, cloudAlertsSignedIn: true);
    _persist(merged);
  }

  bool _shouldSyncAlerts() {
    if (ref.read(useDemoCatalogSeedProvider)) return false;
    final firebase = ref.read(firebaseSyncServiceProvider);
    return firebase.isReady && firebase.currentUser != null;
  }
}

final notificationsControllerProvider =
    NotifierProvider<NotificationsController, NotificationsState>(
      NotificationsController.new,
    );
