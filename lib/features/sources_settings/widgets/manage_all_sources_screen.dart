part of '../settings_subscreens.dart';

class ManageAllSourcesScreen extends ConsumerWidget {
  const ManageAllSourcesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final sources = ref.watch(sourcesControllerProvider);
    final controller = ref.read(sourcesControllerProvider.notifier);
    final priorityMode = ref.watch(
      featureFlagsProvider.select((f) => f.sourcePriorityMode),
    );
    final flagsCtrl = ref.read(featureFlagsProvider.notifier);
    final enabledCount = sources.where((s) => s.isEnabled).length;
    final overRecommended =
        enabledCount > SourcesController.recommendedMaxEnabledSources;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        title: Text('Manage Sources', style: tokens.titleSection),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Add Source',
            onPressed: () => showAddSourceSheet(context),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.gutterLg,
              vertical: tokens.gutterSm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GlassContainer(
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: [
                      _priorityPill(
                        tokens,
                        label: 'Auto Best Quality',
                        active:
                            priorityMode == SourcePriorityMode.autoBestQuality,
                        onTap: () => flagsCtrl.setSourcePriorityMode(
                          SourcePriorityMode.autoBestQuality,
                        ),
                      ),
                      _priorityPill(
                        tokens,
                        label: 'My Drag Order',
                        active:
                            priorityMode == SourcePriorityMode.strictUserOrder,
                        onTap: () => flagsCtrl.setSourcePriorityMode(
                          SourcePriorityMode.strictUserOrder,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: tokens.gutterXs),
                Text(
                  'Swipe right/left or tap trash to delete. Drag handles set priority order.',
                  style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
                ),
                if (overRecommended) ...[
                  SizedBox(height: tokens.gutterXs),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.gutterMd,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.warning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(tokens.radiusCard),
                      border: Border.all(
                        color: tokens.warning.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      '$enabledCount active sources enabled. Keep <=${SourcesController.recommendedMaxEnabledSources} enabled for fastest play.',
                      style: tokens.badgeMicro.copyWith(color: tokens.warning),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: sources.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.gutterLg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.extension_off_outlined,
                            size: 40,
                            color: tokens.textSecondary,
                          ),
                          SizedBox(height: tokens.gutterMd),
                          Text('No Sources Added', style: tokens.titleSection),
                          SizedBox(height: tokens.gutterXs),
                          Text(
                            'Tap + to add your JSON, JS, or M3U8 media source.',
                            textAlign: TextAlign.center,
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: EdgeInsets.all(tokens.gutterLg),
                    itemCount: sources.length,
                    onReorderItem: controller.reorder,
                    itemBuilder: (context, index) {
                      final src = sources[index];
                      return Padding(
                        key: ValueKey('manage-${src.id}'),
                        padding: EdgeInsets.only(bottom: tokens.gutterSm),
                        child: Dismissible(
                          key: ValueKey('dismiss-manage-${src.id}'),
                          direction: DismissDirection.horizontal,
                          onDismissed: (_) => controller.removeSource(src.id),
                          background: Container(
                            alignment: Alignment.centerLeft,
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.gutterLg,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.danger.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(
                                tokens.radiusCard,
                              ),
                            ),
                            child: Icon(
                              Icons.delete_outline_rounded,
                              color: tokens.danger,
                            ),
                          ),
                          secondaryBackground: Container(
                            alignment: Alignment.centerRight,
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.gutterLg,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.danger.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(
                                tokens.radiusCard,
                              ),
                            ),
                            child: Icon(
                              Icons.delete_outline_rounded,
                              color: tokens.danger,
                            ),
                          ),
                          child: Material(
                            color: tokens.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                tokens.radiusCard,
                              ),
                              side: BorderSide(color: tokens.borderHairline),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              leading: ReorderableDragStartListener(
                                index: index,
                                child: Icon(
                                  Icons.drag_handle_rounded,
                                  color: tokens.textSecondary,
                                ),
                              ),
                              title: Text(src.name, style: tokens.titleCard),
                              subtitle: Text(
                                () {
                                  final cooldown = controller.cooldownRemaining(
                                    src.id,
                                  );
                                  if (cooldown != null) {
                                    final mins = (cooldown.inMinutes + 1).clamp(
                                      1,
                                      10,
                                    );
                                    return '${src.kind.name.toUpperCase()} · Cooldown (${mins}m)';
                                  }
                                  return '${src.kind.name.toUpperCase()} · ${src.isOnline ? 'Online${src.latencyMs > 0 ? ' · ${src.latencyMs}ms' : ''}' : 'Offline'}';
                                }(),
                                style: tokens.badgeMicro.copyWith(
                                  color:
                                      controller.cooldownRemaining(src.id) !=
                                          null
                                      ? tokens.danger
                                      : (src.isOnline
                                            ? tokens.success
                                            : tokens.warning),
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (controller.cooldownRemaining(src.id) !=
                                      null)
                                    TextButton(
                                      onPressed: () =>
                                          controller.retrySource(src.id),
                                      child: Text(
                                        'Retry',
                                        style: tokens.badgeMicro.copyWith(
                                          color: tokens.accentPrimary,
                                        ),
                                      ),
                                    ),
                                  Switch.adaptive(
                                    value: src.isEnabled,
                                    onChanged: (v) =>
                                        controller.toggleSource(src.id, v),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete source',
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      color: tokens.danger,
                                    ),
                                    onPressed: () =>
                                        controller.removeSource(src.id),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.all(tokens.gutterLg),
              child: SizedBox(
                width: double.infinity,
                child: GlassPillButton(
                  label: 'Test All Sources',
                  icon: Icons.network_check_rounded,
                  onTap: controller.pingAllSources,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _priorityPill(
    PrisvaTokens tokens, {
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 36),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? tokens.accentPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(tokens.radiusPill),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.badgeMicro.copyWith(
              color: active ? tokens.onAccent : tokens.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

@immutable
class _ApiProbeResult {
  const _ApiProbeResult({
    required this.name,
    required this.ok,
    required this.detail,
    this.latencyMs,
  });

  final String name;
  final bool ok;
  final String detail;
  final int? latencyMs;
}
