import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_surface.dart';

final dockMinimizedProvider = StateProvider<bool>((ref) => false);

class DockItem {
  const DockItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.semanticsId,
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String semanticsId;
}

const kDefaultDockItems = <DockItem>[
  DockItem(
    id: 'home',
    label: 'Home',
    icon: CupertinoIcons.house,
    selectedIcon: CupertinoIcons.house_fill,
    semanticsId: 'nav_tab_home',
  ),
  DockItem(
    id: 'discover',
    label: 'Discover',
    icon: CupertinoIcons.compass,
    selectedIcon: CupertinoIcons.compass_fill,
    semanticsId: 'nav_tab_discover',
  ),
  DockItem(
    id: 'library',
    label: 'Library',
    icon: CupertinoIcons.square_stack_3d_up,
    selectedIcon: CupertinoIcons.square_stack_3d_up_fill,
    semanticsId: 'nav_tab_library',
  ),
  DockItem(
    id: 'offline',
    label: 'Downloads',
    icon: CupertinoIcons.arrow_down_circle,
    selectedIcon: CupertinoIcons.arrow_down_circle_fill,
    semanticsId: 'nav_tab_downloads',
  ),
];

/// Multi-style adaptive Bottom Navigation supporting 5 user-selectable aesthetics
/// (`liquidCapsule`, `classicDocked`, `floatingDots`, `m3Expressive`, `compactGesture`),
/// customizable search placement, label modes, hidden tabs, and scroll behavior.
class LiquidDock extends ConsumerStatefulWidget {
  const LiquidDock({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelected,
    required this.onSearch,
    required this.minimized,
    required this.onRestore,
    required this.onMinimize,
  });

  final List<DockItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onSearch;
  final bool minimized;
  final VoidCallback onRestore;
  final VoidCallback onMinimize;

  @override
  ConsumerState<LiquidDock> createState() => _LiquidDockState();
}

class _LiquidDockState extends ConsumerState<LiquidDock>
    with SingleTickerProviderStateMixin {
  static const double _pillHeight = 64;
  static const double _searchSize = 56;
  static const double _padding = 5;

  late final AnimationController _lens = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: 1,
  );
  int _from = 0;
  double? _dragPos;
  int? _lastDragSlot;
  double _dragStretch = 0.0;
  double _verticalDragDistance = 0;
  bool _verticalDragHandled = false;

  @override
  void initState() {
    super.initState();
    _from = widget.currentIndex;
  }

  @override
  void didUpdateWidget(covariant LiquidDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex == widget.currentIndex) return;
    _from = oldWidget.currentIndex;
    if (_dragPos != null) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _lens.value = 1;
    } else {
      _lens.forward(from: 0);
    }
  }

  void _handleHorizontalDragStart(
    DragStartDetails details, {
    required double width,
    required List<({int branchIndex, DockItem item})> entries,
    required bool includeSearchTab,
  }) {
    final totalTabs = entries.length + (includeSearchTab ? 1 : 0);
    if (totalTabs <= 1 || width <= _padding * 2) return;
    final tabWidth = (width - _padding * 2) / totalTabs;
    final pos =
        ((details.localPosition.dx - _padding - tabWidth / 2) / tabWidth).clamp(
          0.0,
          (totalTabs - 1).toDouble(),
        );
    final slot = pos.round().clamp(0, totalTabs - 1);
    setState(() {
      _dragPos = pos;
      _lastDragSlot = slot;
      _dragStretch = 0.04;
    });
    HapticFeedback.selectionClick();
    if (slot < entries.length &&
        entries[slot].branchIndex != widget.currentIndex) {
      widget.onSelected(entries[slot].branchIndex);
    }
  }

  void _handleHorizontalDragUpdate(
    DragUpdateDetails details, {
    required double width,
    required List<({int branchIndex, DockItem item})> entries,
    required bool includeSearchTab,
  }) {
    final currentPos = _dragPos;
    if (currentPos == null || width <= _padding * 2) return;
    final totalTabs = entries.length + (includeSearchTab ? 1 : 0);
    final tabWidth = (width - _padding * 2) / totalTabs;
    final nextPos = (currentPos + details.delta.dx / tabWidth).clamp(
      0.0,
      (totalTabs - 1).toDouble(),
    );
    final slot = nextPos.round().clamp(0, totalTabs - 1);
    final stretch = (details.delta.dx.abs() * 0.015).clamp(0.02, 0.16);
    final slotChanged = slot != _lastDragSlot;
    setState(() {
      _dragPos = nextPos;
      _dragStretch = stretch;
      _lastDragSlot = slot;
    });
    if (slotChanged) {
      HapticFeedback.selectionClick();
      if (slot < entries.length &&
          entries[slot].branchIndex != widget.currentIndex) {
        widget.onSelected(entries[slot].branchIndex);
      }
    }
  }

  void _handleHorizontalDragEnd({
    required List<({int branchIndex, DockItem item})> entries,
    required bool includeSearchTab,
  }) {
    final dragPos = _dragPos;
    if (dragPos == null) return;
    final totalTabs = entries.length + (includeSearchTab ? 1 : 0);
    final targetSlot = dragPos.round().clamp(0, totalTabs - 1);
    setState(() {
      _dragPos = null;
      _lastDragSlot = null;
      _dragStretch = 0.0;
    });
    if (targetSlot < entries.length) {
      final branch = entries[targetSlot].branchIndex;
      if (branch != widget.currentIndex) {
        widget.onSelected(branch);
      }
    } else if (includeSearchTab) {
      HapticFeedback.lightImpact();
      widget.onSearch();
    }
    if (!MediaQuery.disableAnimationsOf(context)) {
      _lens.forward(from: 0.72);
    }
  }

  @override
  void dispose() {
    _lens.dispose();
    super.dispose();
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    _verticalDragDistance += details.delta.dy;
    if (_verticalDragHandled) return;

    final shouldRestore = widget.minimized && _verticalDragDistance <= -28;
    final shouldMinimize = !widget.minimized && _verticalDragDistance >= 28;
    if (!shouldRestore && !shouldMinimize) return;

    _verticalDragHandled = true;
    HapticFeedback.selectionClick();
    if (shouldRestore) {
      widget.onRestore();
    } else {
      widget.onMinimize();
    }
  }

  void _resetVerticalDrag(DragEndDetails _) {
    _verticalDragDistance = 0;
    _verticalDragHandled = false;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final themeState = ref.watch(themeControllerProvider);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final noMotion = MediaQuery.disableAnimationsOf(context);

    final navStyle = themeState.bottomNavStyle;
    final searchPlacement = themeState.navSearchPlacement;
    final labelMode = themeState.navLabelMode;
    final scrollBehavior = themeState.navScrollBehavior;

    final byId = <String, ({int branchIndex, DockItem item})>{
      for (var i = 0; i < widget.items.length; i++)
        widget.items[i].id: (branchIndex: i, item: widget.items[i]),
    };
    final visibleEntries = <({int branchIndex, DockItem item})>[];
    for (final id in themeState.navTabOrder) {
      final entry = byId.remove(id);
      if (entry != null &&
          (entry.item.id == 'home' ||
              !themeState.hiddenNavTabs.contains(entry.item.id))) {
        visibleEntries.add(entry);
      }
    }
    for (final entry in byId.values) {
      if (entry.item.id == 'home' ||
          !themeState.hiddenNavTabs.contains(entry.item.id)) {
        visibleEntries.add(entry);
      }
    }
    if (visibleEntries.isEmpty && widget.items.isNotEmpty) {
      visibleEntries.add((branchIndex: 0, item: widget.items.first));
    }

    final effectiveMinimized = scrollBehavior == PrisvaNavScrollBehavior.pinned
        ? false
        : widget.minimized;
    final hideCompletely =
        scrollBehavior == PrisvaNavScrollBehavior.hide && effectiveMinimized;

    if (navStyle == PrisvaBottomNavStyle.classicDocked ||
        navStyle == PrisvaBottomNavStyle.m3Expressive) {
      return AnimatedSlide(
        duration: noMotion ? Duration.zero : const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        offset: hideCompletely ? const Offset(0, 1.1) : Offset.zero,
        child: _buildDockedBar(
          context,
          tokens: tokens,
          bottomInset: bottomInset,
          entries: visibleEntries,
          searchInBar: searchPlacement == PrisvaNavSearchPlacement.inNavBar,
          isM3: navStyle == PrisvaBottomNavStyle.m3Expressive,
          labelMode: labelMode,
        ),
      );
    }

    final showDetachedSearch =
        searchPlacement == PrisvaNavSearchPlacement.detachedCircle;
    final isCompactGesture = navStyle == PrisvaBottomNavStyle.compactGesture;
    final isMinimizedPill = effectiveMinimized || isCompactGesture;
    final pillWidth = isMinimizedPill ? _pillHeight : double.infinity;

    return AnimatedSlide(
      duration: noMotion ? Duration.zero : const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      offset: hideCompletely ? const Offset(0, 1.2) : Offset.zero,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 0, 14, bottomInset + 12),
        child: MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: PrisvaLayout.clampedChromeTextScaler(context)),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final reservedSearch = showDetachedSearch
                  ? (_searchSize + 10)
                  : 0;
              final fullWidth = (constraints.maxWidth - reservedSearch).clamp(
                140.0,
                constraints.maxWidth,
              );
              final effectiveWidth = isMinimizedPill ? pillWidth : fullWidth;
              final includeSearchInBar =
                  searchPlacement == PrisvaNavSearchPlacement.inNavBar;
              final pillBody = AnimatedContainer(
                duration: noMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                width: effectiveWidth,
                height: navStyle == PrisvaBottomNavStyle.floatingDots
                    ? 58
                    : _pillHeight,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onVerticalDragStart: (_) {
                    _verticalDragDistance = 0;
                    _verticalDragHandled = false;
                  },
                  onVerticalDragUpdate: _handleVerticalDragUpdate,
                  onVerticalDragEnd: _resetVerticalDrag,
                  onVerticalDragCancel: () {
                    _verticalDragDistance = 0;
                    _verticalDragHandled = false;
                  },
                  onHorizontalDragStart: isMinimizedPill
                      ? null
                      : (d) => _handleHorizontalDragStart(
                          d,
                          width: effectiveWidth,
                          entries: visibleEntries,
                          includeSearchTab: includeSearchInBar,
                        ),
                  onHorizontalDragUpdate: isMinimizedPill
                      ? null
                      : (d) => _handleHorizontalDragUpdate(
                          d,
                          width: effectiveWidth,
                          entries: visibleEntries,
                          includeSearchTab: includeSearchInBar,
                        ),
                  onHorizontalDragEnd: isMinimizedPill
                      ? null
                      : (_) => _handleHorizontalDragEnd(
                          entries: visibleEntries,
                          includeSearchTab: includeSearchInBar,
                        ),
                  onHorizontalDragCancel: isMinimizedPill
                      ? null
                      : () => _handleHorizontalDragEnd(
                          entries: visibleEntries,
                          includeSearchTab: includeSearchInBar,
                        ),
                  child: _buildFloatingPill(
                    tokens,
                    width: effectiveWidth,
                    entries: visibleEntries,
                    minimized: isMinimizedPill,
                    dotsStyle: navStyle == PrisvaBottomNavStyle.floatingDots,
                    includeSearchTab: includeSearchInBar,
                    labelMode: labelMode,
                  ),
                ),
              );
              return Row(
                children: [
                  if (isMinimizedPill)
                    pillBody
                  else
                    Expanded(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: fullWidth),
                        child: pillBody,
                      ),
                    ),
                  if (showDetachedSearch) ...[
                    const SizedBox(width: 10),
                    if (isMinimizedPill) const Spacer(),
                    _SearchButton(size: _searchSize, onTap: widget.onSearch),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDockedBar(
    BuildContext context, {
    required PrisvaTokens tokens,
    required double bottomInset,
    required List<({int branchIndex, DockItem item})> entries,
    required bool searchInBar,
    required bool isM3,
    required PrisvaNavLabelMode labelMode,
  }) {
    final totalItems = entries.length + (searchInBar ? 1 : 0);
    return GlassSurface(
      style: GlassStyle.frosted,
      borderRadius: BorderRadius.zero,
      padding: EdgeInsets.fromLTRB(8, 6, 8, bottomInset + 6),
      child: MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: PrisvaLayout.clampedChromeTextScaler(context)),
        child: Row(
          children: [
            for (final entry in entries)
              Expanded(
                child: _buildDockedTab(
                  tokens: tokens,
                  selected: entry.branchIndex == widget.currentIndex,
                  item: entry.item,
                  index: entry.branchIndex,
                  total: totalItems,
                  isM3: isM3,
                  labelMode: labelMode,
                  onTap: () {
                    if (entry.branchIndex != widget.currentIndex) {
                      HapticFeedback.selectionClick();
                    }
                    widget.onSelected(entry.branchIndex);
                  },
                ),
              ),
            if (searchInBar)
              Expanded(
                child: _buildDockedTab(
                  tokens: tokens,
                  selected: false,
                  item: const DockItem(
                    id: 'search',
                    label: 'Search',
                    icon: Icons.search_rounded,
                    selectedIcon: Icons.search_rounded,
                    semanticsId: 'nav_tab_search',
                  ),
                  index: entries.length,
                  total: totalItems,
                  isM3: isM3,
                  labelMode: labelMode,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    widget.onSearch();
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDockedTab({
    required PrisvaTokens tokens,
    required bool selected,
    required DockItem item,
    required int index,
    required int total,
    required bool isM3,
    required PrisvaNavLabelMode labelMode,
    required VoidCallback onTap,
  }) {
    final showLabel = switch (labelMode) {
      PrisvaNavLabelMode.always => true,
      PrisvaNavLabelMode.activeOnly => selected,
      PrisvaNavLabelMode.iconsOnly => false,
    };
    final color = selected ? tokens.accentPrimary : tokens.textSecondary;

    return Semantics(
      identifier: item.semanticsId,
      selected: selected,
      button: true,
      label: '${item.label}, tab ${index + 1} of $total',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: EdgeInsets.symmetric(
                  horizontal: isM3 && selected ? 16 : 6,
                  vertical: isM3 ? 4 : 2,
                ),
                decoration: isM3 && selected
                    ? BoxDecoration(
                        color: tokens.accentPrimary.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                      )
                    : null,
                child: Icon(
                  selected ? item.selectedIcon : item.icon,
                  size: 22,
                  color: color,
                ),
              ),
              if (showLabel) ...[
                const SizedBox(height: 2),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.badgeMicro.copyWith(
                    fontSize: 10.5,
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingPill(
    PrisvaTokens tokens, {
    required double width,
    required List<({int branchIndex, DockItem item})> entries,
    required bool minimized,
    required bool dotsStyle,
    required bool includeSearchTab,
    required PrisvaNavLabelMode labelMode,
  }) {
    final totalTabs = entries.length + (includeSearchTab ? 1 : 0);
    final tabWidth = (width - _padding * 2) / totalTabs;
    final activePos = entries
        .indexWhere((e) => e.branchIndex == widget.currentIndex)
        .clamp(0, entries.length - 1);
    final current = entries[activePos].item;

    return GlassSurface(
      style: GlassStyle.clear,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              ignoring: minimized,
              child: AnimatedOpacity(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 160),
                opacity: minimized ? 0 : 1,
                child: Stack(
                  children: [
                    if (!dotsStyle)
                      AnimatedBuilder(
                        animation: _lens,
                        builder: (context, _) {
                          double leftAt(int index) =>
                              _padding + index * tabWidth;
                          final double left;
                          final double right;
                          if (_dragPos != null) {
                            final clamped = _dragPos!.clamp(
                              0.0,
                              (totalTabs - 1).toDouble(),
                            );
                            left = _padding + clamped * tabWidth;
                            right = left + tabWidth;
                          } else {
                            final progress = _lens.value;
                            final fromPos = entries
                                .indexWhere((e) => e.branchIndex == _from)
                                .clamp(0, totalTabs - 1);
                            final toPos = activePos;
                            final forward = toPos >= fromPos;
                            final leading = Curves.easeOutCubic.transform(
                              progress,
                            );
                            final trailing = Curves.easeInOutCubic.transform(
                              ((progress - 0.15) / 0.85).clamp(0.0, 1.0),
                            );
                            left = _lerp(
                              leftAt(fromPos),
                              leftAt(toPos),
                              forward ? trailing : leading,
                            );
                            right = _lerp(
                              leftAt(fromPos) + tabWidth,
                              leftAt(toPos) + tabWidth,
                              forward ? leading : trailing,
                            );
                          }
                          final stretch = _dragPos != null
                              ? _dragStretch
                              : (1.0 - (_lens.value - 0.5).abs() * 2.0).clamp(
                                      0.0,
                                      1.0,
                                    ) *
                                    0.06;
                          return Positioned(
                            left: left,
                            width: (right - left).clamp(0.0, width),
                            top: _padding,
                            bottom: _padding,
                            child: Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.diagonal3Values(
                                1.0 + stretch,
                                1.0 - (stretch * 0.35),
                                1.0,
                              ),
                              child: GlassSurface(
                                style: GlassStyle.tinted,
                                blurSigma: 0,
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusPill,
                                ),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          );
                        },
                      ),
                    Padding(
                      padding: const EdgeInsets.all(_padding),
                      child: Row(
                        children: [
                          for (final entry in entries)
                            Expanded(
                              child: _buildTab(
                                tokens,
                                entry.branchIndex,
                                entry.item,
                                totalTabs: totalTabs,
                                dotsStyle: dotsStyle,
                                labelMode: labelMode,
                              ),
                            ),
                          if (includeSearchTab)
                            Expanded(
                              child: _buildSearchTab(
                                tokens,
                                dotsStyle: dotsStyle,
                                labelMode: labelMode,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !minimized,
              child: AnimatedOpacity(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 160),
                opacity: minimized ? 1 : 0,
                child: Semantics(
                  button: true,
                  label: '${current.label}. Expand navigation',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onRestore();
                    },
                    child: Stack(
                      children: [
                        Positioned(
                          top: 6,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Container(
                              width: 22,
                              height: 3,
                              decoration: BoxDecoration(
                                color: tokens.textSecondary.withValues(
                                  alpha: 0.68,
                                ),
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusPill,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                current.selectedIcon,
                                size: 22,
                                color: tokens.accentPrimary,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                current.label,
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                style: tokens.badgeMicro.copyWith(
                                  fontSize: 10,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTab(
    PrisvaTokens tokens,
    int index,
    DockItem item, {
    required int totalTabs,
    required bool dotsStyle,
    required PrisvaNavLabelMode labelMode,
  }) {
    final selected = index == widget.currentIndex;
    final color = selected
        ? (dotsStyle ? tokens.accentPrimary : tokens.textPrimary)
        : tokens.textSecondary;
    final showLabel = dotsStyle
        ? labelMode == PrisvaNavLabelMode.always
        : switch (labelMode) {
            PrisvaNavLabelMode.always => true,
            PrisvaNavLabelMode.activeOnly => selected,
            PrisvaNavLabelMode.iconsOnly => false,
          };

    return Semantics(
      identifier: item.semanticsId,
      selected: selected,
      button: true,
      label: '${item.label}, tab ${index + 1} of $totalTabs',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!selected) HapticFeedback.selectionClick();
          widget.onSelected(index);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? item.selectedIcon : item.icon,
                size: 22,
                color: color,
              ),
              if (dotsStyle && selected) ...[
                const SizedBox(height: 3),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: tokens.accentPrimary,
                    shape: BoxShape.circle,
                  ),
                ),
              ] else if (showLabel) ...[
                const SizedBox(height: 2),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.badgeMicro.copyWith(
                    fontSize: 10.5,
                    color: color,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchTab(
    PrisvaTokens tokens, {
    required bool dotsStyle,
    required PrisvaNavLabelMode labelMode,
  }) {
    final showLabel = labelMode == PrisvaNavLabelMode.always && !dotsStyle;
    return Semantics(
      button: true,
      label: 'Universal search',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onSearch();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.search_rounded, size: 22, color: tokens.textSecondary),
              if (showLabel) ...[
                const SizedBox(height: 2),
                Text(
                  'Search',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.badgeMicro.copyWith(
                    fontSize: 10.5,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static double _lerp(double start, double end, double progress) =>
      start + (end - start) * progress;
}

class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.size, required this.onTap});

  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      button: true,
      label: 'Universal search',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: GlassSurface(
          style: GlassStyle.clear,
          width: size,
          height: size,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          child: Icon(
            Icons.search_rounded,
            size: 24,
            color: tokens.textPrimary,
          ),
        ),
      ),
    );
  }
}
