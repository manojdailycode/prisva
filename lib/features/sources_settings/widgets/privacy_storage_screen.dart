part of '../settings_subscreens.dart';

class PrivacyStorageScreen extends ConsumerStatefulWidget {
  const PrivacyStorageScreen({super.key});

  @override
  ConsumerState<PrivacyStorageScreen> createState() =>
      _PrivacyStorageScreenState();
}

class _PrivacyStorageScreenState extends ConsumerState<PrivacyStorageScreen> {
  bool _backupBusy = false;

  String _accessLabel(PrisvaPermissionAccess? access) {
    switch (access) {
      case PrisvaPermissionAccess.granted:
        return 'Allowed';
      case PrisvaPermissionAccess.permanentlyDenied:
      case PrisvaPermissionAccess.restricted:
        return 'Off in Settings';
      case PrisvaPermissionAccess.denied:
        return 'Ask When Needed';
      case null:
        return 'Checking...';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final flags = ref.watch(featureFlagsProvider);
    final flagController = ref.read(featureFlagsProvider.notifier);
    final permMap = ref.watch(permissionsStatusProvider).valueOrNull;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: const Text('Privacy & Permissions')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          MediaQuery.paddingOf(context).bottom + tokens.gutterXl + 16,
        ),
        children: [
          Text(
            'APP PERMISSIONS (JUST-IN-TIME)',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: tokens.gutterSm),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ...PrisvaPermissionScope.values.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final scope = entry.value;
                  final access = permMap?[scope];
                  final isGranted = access == PrisvaPermissionAccess.granted;
                  final isOff =
                      access == PrisvaPermissionAccess.permanentlyDenied ||
                      access == PrisvaPermissionAccess.restricted;
                  return Column(
                    children: [
                      ListTile(
                        leading: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color:
                                (isGranted
                                        ? tokens.success
                                        : tokens.accentPrimary)
                                    .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Icon(
                            scope == PrisvaPermissionScope.mediaStorage
                                ? Icons.video_file_outlined
                                : Icons.notifications_active_outlined,
                            size: 18,
                            color: isGranted
                                ? tokens.success
                                : tokens.accentPrimary,
                          ),
                        ),
                        title: Text(scope.title, style: tokens.titleCard),
                        subtitle: Text(
                          scope.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.metaLabel,
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isGranted
                                ? tokens.success.withValues(alpha: 0.15)
                                : (isOff
                                      ? tokens.danger.withValues(alpha: 0.15)
                                      : tokens.surfaceElevated),
                            borderRadius: BorderRadius.circular(
                              tokens.radiusPill,
                            ),
                            border: Border.all(
                              color: isGranted
                                  ? tokens.success.withValues(alpha: 0.4)
                                  : tokens.borderHairline,
                            ),
                          ),
                          child: Text(
                            _accessLabel(access),
                            style: tokens.badgeMicro.copyWith(
                              color: isGranted
                                  ? tokens.success
                                  : (isOff
                                        ? tokens.danger
                                        : tokens.textSecondary),
                            ),
                          ),
                        ),
                        onTap: () async {
                          final service = ref.read(
                            prisvaPermissionServiceProvider,
                          );
                          if (isGranted) {
                            PrisvaToast.show(
                              context,
                              '${scope.title} is already allowed.',
                            );
                            return;
                          }
                          await service.ensurePermission(
                            context,
                            scope,
                            forcePrompt: true,
                          );
                          ref.invalidate(permissionsStatusProvider);
                        },
                      ),
                      if (idx == 0)
                        Divider(
                          height: 1,
                          indent: 62,
                          color: tokens.borderHairline,
                        ),
                    ],
                  );
                }),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'PRIVACY',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: tokens.gutterSm),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  title: Text('Incognito Mode', style: tokens.titleCard),
                  subtitle: Text(
                    'Pause watch history & tracker syncing',
                    style: tokens.metaLabel,
                  ),
                  value: flags.incognitoMode,
                  onChanged: flagController.toggleIncognito,
                ),
                Divider(height: 1, indent: 16, color: tokens.borderHairline),
                ListTile(
                  title: Text(
                    'Clear Watch History',
                    style: tokens.titleCard.copyWith(color: tokens.danger),
                  ),
                  onTap: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Clear Watch History?'),
                        content: const Text(
                          'This will remove all chronological watch progress from this device.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: Text(
                              'Clear',
                              style: TextStyle(color: tokens.danger),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true || !context.mounted) return;
                    ref.read(libraryControllerProvider.notifier).clearHistory();
                    if (context.mounted) {
                      PrisvaToast.show(
                        context,
                        'Watch history cleared',
                        icon: Icons.delete_sweep_outlined,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'STORAGE BREAKDOWN',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: tokens.gutterSm),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.all(tokens.gutterLg),
                  child: Text(
                    'Device-local encrypted vault · Zero cloud tracking unless signed in',
                    style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
                  ),
                ),
                Divider(height: 1, indent: 16, color: tokens.borderHairline),
                SwitchListTile.adaptive(
                  title: Text(
                    'Auto-Delete Watched Downloads',
                    style: tokens.titleCard,
                  ),
                  value: flags.autoDeleteWatched,
                  onChanged: flagController.toggleAutoDeleteWatched,
                ),
                Divider(height: 1, indent: 16, color: tokens.borderHairline),
                ListTile(
                  title: Text(
                    'Clear Image & Thumbnail Cache',
                    style: tokens.titleCard,
                  ),
                  onTap: () {
                    PaintingBinding.instance.imageCache.clear();
                    PrisvaToast.show(
                      context,
                      'Cleared image memory cache',
                      icon: Icons.cleaning_services_outlined,
                    );
                  },
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'BACKUP & RESTORE (DOWNLOADS .JSON)',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: tokens.gutterSm),
          Consumer(
            builder: (context, ref, _) {
              final libState = ref.watch(libraryControllerProvider);
              final sources = ref.watch(sourcesControllerProvider);
              final alertsCount = ref
                  .watch(notificationsControllerProvider)
                  .items
                  .where((i) => i.category == NotificationCategory.upcoming)
                  .length;
              final prefs = ref.watch(sharedPreferencesProvider);
              final lastBackupIso = prefs.getString(
                'prisva_last_local_backup_at',
              );
              final lastBackupFile = prefs.getString(
                'prisva_last_local_backup_file',
              );
              final lastBackupDt = lastBackupIso != null
                  ? DateTime.tryParse(lastBackupIso)
                  : null;
              final lastBackupText = lastBackupDt != null
                  ? 'Last backup: ${_formatBackupStamp(lastBackupDt)}${lastBackupFile != null ? ' · $lastBackupFile' : ''}'
                  : 'No local backup saved yet';

              return Material(
                color: tokens.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusSheet),
                  side: BorderSide(color: tokens.borderHairline),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.all(tokens.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Includes ${libState.entries.length} library · ${libState.history.length} history · ${sources.length} sources · $alertsCount alerts',
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            lastBackupText,
                            style: tokens.badgeMicro.copyWith(
                              color: lastBackupDt != null
                                  ? tokens.success
                                  : tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      indent: 16,
                      color: tokens.borderHairline,
                    ),
                    ListTile(
                      title: Text(
                        'Export Backup (.json)',
                        style: tokens.titleCard,
                      ),
                      subtitle: Text(
                        'Save dated Prisva-Backup.json to Downloads or Drive (keys excluded)',
                        style: tokens.metaLabel,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        if (_backupBusy) return;
                        setState(() => _backupBusy = true);
                        final now = DateTime.now();
                        final stamp =
                            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
                        final fileName = 'Prisva-Backup-$stamp.json';
                        final alerts = ref
                            .read(notificationsControllerProvider)
                            .items;
                        final jsonStr = ref
                            .read(libraryControllerProvider.notifier)
                            .exportBackupJson(sources: sources, alerts: alerts);
                        try {
                          final savedUri = await FilePicker.saveFile(
                            dialogTitle: 'Save Prisva Backup to Downloads',
                            fileName: fileName,
                            bytes: utf8.encode(jsonStr),
                          );
                          if (savedUri == null) return;
                          await prefs.setString(
                            'prisva_last_local_backup_at',
                            now.toIso8601String(),
                          );
                          await prefs.setString(
                            'prisva_last_local_backup_file',
                            fileName,
                          );
                          ref.invalidate(libraryControllerProvider);
                          if (!context.mounted) return;
                          PrisvaToast.show(
                            context,
                            'Saved $fileName ✓',
                            icon: Icons.download_done_rounded,
                          );
                        } catch (_) {
                          if (!context.mounted) return;
                          PrisvaToast.show(
                            context,
                            'Could not open Downloads file picker',
                            icon: Icons.error_outline_rounded,
                            isError: true,
                          );
                        } finally {
                          if (mounted) setState(() => _backupBusy = false);
                        }
                      },
                    ),
                    Divider(
                      height: 1,
                      indent: 16,
                      color: tokens.borderHairline,
                    ),
                    ListTile(
                      title: Text(
                        'Import Backup (.json)',
                        style: tokens.titleCard,
                      ),
                      subtitle: Text(
                        'Pick a saved Prisva-Backup JSON file to restore Library, History, Sources & Alerts',
                        style: tokens.metaLabel,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        if (_backupBusy) return;
                        setState(() => _backupBusy = true);
                        try {
                          final allowed = await ref
                              .read(prisvaPermissionServiceProvider)
                              .ensurePermission(
                                context,
                                PrisvaPermissionScope.mediaStorage,
                              );
                          if (!allowed || !context.mounted) return;
                          final picked = await FilePicker.pickFile(
                            type: FileType.custom,
                            allowedExtensions: ['json'],
                          );
                          if (picked != null) {
                            final raw = utf8.decode(await picked.readAsBytes());
                            final result = ref
                                .read(libraryControllerProvider.notifier)
                                .importFullBackupJson(raw);
                            if (result.ok) {
                              ref
                                  .read(sourcesControllerProvider.notifier)
                                  .mergeBackupSources(result.sources);
                              ref
                                  .read(
                                    notificationsControllerProvider.notifier,
                                  )
                                  .applyCloudAlerts(result.alerts);
                            }
                            if (!context.mounted) return;
                            PrisvaToast.show(
                              context,
                              result.ok
                                  ? 'Restored ${result.restoredLibraryCount} titles, ${result.restoredHistoryCount} history'
                                  : 'Invalid backup JSON',
                              isError: !result.ok,
                            );
                          }
                        } catch (_) {
                        } finally {
                          if (mounted) setState(() => _backupBusy = false);
                        }
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  static String _formatBackupStamp(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year} $hh:$mm';
  }
}

/// `S7`: Manage All Sources screen with priority reordering & ping test.
