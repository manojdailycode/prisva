import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_surface.dart';

final dockMinimizedProvider = StateProvider<bool>((ref) => false);

class DockItem {
  const DockItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.semanticsId,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String semanticsId;
}

const kDefaultDockItems = <DockItem>[
  DockItem(
    label: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    semanticsId: 'nav_tab_home',
  ),
  DockItem(
    label: 'Discover',
    icon: Icons.explore_outlined,
    selectedIcon: Icons.explore_rounded,
    semanticsId: 'nav_tab_discover',
  ),
  DockItem(
    label: 'Library',
    icon: Icons.video_library_outlined,
    selectedIcon: Icons.video_library_rounded,
    semanticsId: 'nav_tab_library',
  ),
  DockItem(
    label: 'Downloads',
    icon: Icons.download_for_offline_outlined,
    selectedIcon: Icons.download_for_offline_rounded,
    semanticsId: 'nav_tab_downloads',
  ),
];

class LiquidDock extends StatefulWidget {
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
  State<LiquidDock> createState() => _LiquidDockState();
}

class _LiquidDockState extends State<LiquidDock>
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
  int _to = 0;
  double _verticalDragDistance = 0;
  bool _verticalDragHandled = false;

  @override
  void initState() {
    super.initState();
    _from = _to = widget.currentIndex;
  }

  @override
  void didUpdateWidget(covariant LiquidDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex == widget.currentIndex) return;
    _from = oldWidget.currentIndex;
    _to = widget.currentIndex;
    if (MediaQuery.disableAnimationsOf(context)) {
      _lens.value = 1;
    } else {
      _lens.forward(from: 0);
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
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final noMotion = MediaQuery.disableAnimationsOf(context);
    final pillWidth = widget.minimized ? _pillHeight : double.infinity;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, bottomInset + 12),
      child: MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: PrisvaLayout.clampedChromeTextScaler(context)),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final fullWidth = constraints.maxWidth - _searchSize - 10;
            final effectiveWidth = widget.minimized ? pillWidth : fullWidth;
            return Row(
              children: [
                AnimatedContainer(
                  duration: noMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  width: effectiveWidth,
                  height: _pillHeight,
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
                    child: _buildPill(tokens, effectiveWidth),
                  ),
                ),
                const SizedBox(width: 10),
                const Spacer(),
                _SearchButton(size: _searchSize, onTap: widget.onSearch),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPill(PrisvaTokens tokens, double width) {
    final count = widget.items.length;
    final tabWidth = (width - _padding * 2) / count;
    final current = widget.items[widget.currentIndex];
    return GlassSurface(
      style: GlassStyle.clear,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              ignoring: widget.minimized,
              child: AnimatedOpacity(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 160),
                opacity: widget.minimized ? 0 : 1,
                child: Stack(
                  children: [
                    AnimatedBuilder(
                      animation: _lens,
                      builder: (context, _) {
                        final progress = _lens.value;
                        final forward = _to >= _from;
                        final leading = Curves.easeOutCubic.transform(progress);
                        final trailing = Curves.easeInOutCubic.transform(
                          ((progress - 0.15) / 0.85).clamp(0.0, 1.0),
                        );
                        double leftAt(int index) => _padding + index * tabWidth;
                        final left = _lerp(
                          leftAt(_from),
                          leftAt(_to),
                          forward ? trailing : leading,
                        );
                        final right = _lerp(
                          leftAt(_from) + tabWidth,
                          leftAt(_to) + tabWidth,
                          forward ? leading : trailing,
                        );
                        return Positioned(
                          left: left,
                          width: (right - left).clamp(0.0, width),
                          top: _padding,
                          bottom: _padding,
                          child: GlassSurface(
                            style: GlassStyle.tinted,
                            blurSigma: 0,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusPill,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        );
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.all(_padding),
                      child: Row(
                        children: [
                          for (var index = 0; index < count; index++)
                            Expanded(
                              child: _buildTab(
                                tokens,
                                index,
                                widget.items[index],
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
              ignoring: !widget.minimized,
              child: AnimatedOpacity(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 160),
                opacity: widget.minimized ? 1 : 0,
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

  Widget _buildTab(PrisvaTokens tokens, int index, DockItem item) {
    final selected = index == widget.currentIndex;
    final color = selected ? tokens.textPrimary : tokens.textSecondary;
    return Semantics(
      identifier: item.semanticsId,
      selected: selected,
      button: true,
      label: '${item.label}, tab ${index + 1} of ${widget.items.length}',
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
              const SizedBox(height: 2),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.badgeMicro.copyWith(fontSize: 10.5, color: color),
              ),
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
