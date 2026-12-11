import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';

/// iOS-style frosted glass settings drawer sliding from bottom.
///
/// Features:
/// - Liquid glass backdrop using GlassContainer
/// - Mood selection with live preview
/// - Playback, Offline, About sections
/// - Respects reduced-motion (instant transitions)
/// - Dismissible by swipe down or tap outside
class GlassSettingsDrawer extends ConsumerStatefulWidget {
  const GlassSettingsDrawer({
    super.key,
    required this.isOpen,
    required this.onClose,
  });

  final bool isOpen;
  final VoidCallback onClose;

  @override
  ConsumerState<GlassSettingsDrawer> createState() => _GlassSettingsDrawerState();
}

class _GlassSettingsDrawerState extends ConsumerState<GlassSettingsDrawer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;
  late final Animation<double> _translateAnimation;
  late final Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _translateAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );
    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );

    if (widget.isOpen) {
      _animationController.forward();
    }
  }

  @override
  void didUpdateWidget(covariant GlassSettingsDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen != oldWidget.isOpen) {
      if (widget.isOpen) {
        _animationController.forward();
      } else {
        _animationController.reverse().then((_) => widget.onClose());
      }
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final themeState = ref.watch(themeControllerProvider);
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    if (reduceMotion) {
      _animationController.duration = Duration.zero;
    }

    return AnimatedBuilder(
      animation: _animationController,
      builder: (context, child) {
        if (!_animationController.isAnimating && !widget.isOpen) {
          return const SizedBox.shrink();
        }

        return GestureDetector(
          onTap: widget.onClose,
          onVerticalDragUpdate: (details) {
            if (details.delta.dy > 10) {
              widget.onClose();
            }
          },
          child: Stack(
            children: [
              // Backdrop
              Opacity(
                opacity: _opacityAnimation.value * 0.4,
                child: Container(color: tokens.canvas),
              ),
              // Drawer panel
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Transform.translate(
                  offset: Offset(0, _translateAnimation.value * 50),
                  child: Opacity(
                    opacity: _opacityAnimation.value,
                    child: _buildDrawerPanel(tokens, themeState),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDrawerPanel(PrisvaTokens tokens, PrisvaThemeState themeState) {
    return SafeArea(
      top: false,
      child: GlassContainer(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusSheet),
        ),
        blurSigma: 24.0,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle + header
            _buildHeader(tokens),
            const SizedBox(height: 8),
            // Settings sections
            _buildAppearanceSection(tokens, themeState),
            _buildDivider(tokens),
            _buildPlaybackSection(tokens, themeState),
            _buildDivider(tokens),
            _buildOfflineSection(tokens),
            _buildDivider(tokens),
            _buildAboutSection(tokens),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(PrisvaTokens tokens) {
    return Column(
      children: [
        // Drag handle
        Container(
          width: 40,
          height: 4,
          margin: const EdgeInsets.only(top: 12, bottom: 8),
          decoration: BoxDecoration(
            color: tokens.textSecondary.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        // Title
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Text('Settings', style: tokens.displayHero.copyWith(fontSize: 20)),
              const Spacer(),
              GlassCircleButton(
                size: 40,
                icon: Icons.close_rounded,
                semanticLabel: 'Close settings',
                onTap: widget.onClose,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAppearanceSection(PrisvaTokens tokens, PrisvaThemeState themeState) {
    return _SettingsSection(
      title: 'Appearance',
      children: [
        _MoodSelector(
          currentMood: themeState.mood,
          onMoodChanged: (mood) =>
              ref.read(themeControllerProvider.notifier).setMood(mood),
        ),
        const SizedBox(height: 12),
        _ToggleRow(
          label: 'Reduce Transparency',
          subtitle: 'Replace glass with solid surfaces for accessibility',
          value: themeState.reduceTransparency,
          onChanged: (value) =>
              ref.read(themeControllerProvider.notifier).setReduceTransparency(value),
        ),
      ],
    );
  }

  Widget _buildPlaybackSection(PrisvaTokens tokens, PrisvaThemeState themeState) {
    return _SettingsSection(
      title: 'Playback',
      children: [
        _ToggleRow(
          label: 'Auto-play Next Episode',
          subtitle: 'Automatically continue to the next episode',
          value: themeState.autoPlayNext,
          onChanged: (value) =>
              ref.read(themeControllerProvider.notifier).setAutoPlayNext(value),
        ),
        const SizedBox(height: 8),
        _ToggleRow(
          label: 'Crossfade Audio',
          subtitle: 'Smooth transitions between tracks',
          value: themeState.crossfadeAudio,
          onChanged: (value) =>
              ref.read(themeControllerProvider.notifier).setCrossfadeAudio(value),
        ),
        const SizedBox(height: 8),
        _ChoiceRow<String>(
          label: 'Audio Quality',
          subtitle: 'Streaming quality preference',
          value: themeState.audioQuality,
          options: const ['Low', 'Medium', 'High', 'Lossless'],
          onChanged: (value) =>
              ref.read(themeControllerProvider.notifier).setAudioQuality(value),
        ),
      ],
    );
  }

  Widget _buildOfflineSection(PrisvaTokens tokens) {
    return _SettingsSection(
      title: 'Offline Downloads',
      children: [
        _ChoiceRow<String>(
          label: 'Download Quality',
          subtitle: 'Video quality for offline storage',
          value: 'High',
          options: const ['Low (480p)', 'Medium (720p)', 'High (1080p)', 'Max (4K)'],
          onChanged: (value) {},
        ),
        const SizedBox(height: 8),
        _ToggleRow(
          label: 'Download on Wi-Fi Only',
          subtitle: 'Prevent mobile data usage for downloads',
          value: true,
          onChanged: (value) {},
        ),
        const SizedBox(height: 8),
        GlassPillButton(
          label: 'Clear All Downloads',
          icon: Icons.delete_sweep_rounded,
          semanticsLabel: 'Clear all downloaded content',
          onTap: () {
            HapticFeedback.mediumImpact();
            // Show confirmation dialog
          },
        ),
      ],
    );
  }

  Widget _buildAboutSection(PrisvaTokens tokens) {
    return _SettingsSection(
      title: 'About',
      children: [
        _InfoRow(label: 'Version', value: '2.1.345'),
        const SizedBox(height: 8),
        GlassPillButton(
          label: 'Terms of Service',
          semanticsLabel: 'Open terms of service',
          onTap: () {},
        ),
        const SizedBox(height: 8),
        GlassPillButton(
          label: 'Privacy Policy',
          semanticsLabel: 'Open privacy policy',
          onTap: () {},
        ),
        const SizedBox(height: 8),
        GlassPillButton(
          label: 'Send Feedback',
          icon: Icons.feedback_rounded,
          semanticsLabel: 'Send feedback to developers',
          onTap: () {},
        ),
        const SizedBox(height: 12),
        Text(
          'Prisva — Made with Liquid Glass',
          style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
        ),
      ],
    );
  }

  Widget _buildDivider(PrisvaTokens tokens) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Divider(
        color: tokens.borderHairline,
        height: 1,
        thickness: 1,
      ),
    );
  }
}

/// Section container with title
class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: tokens.titleSection.copyWith(fontSize: 13)),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

/// Mood selector with visual preview
class _MoodSelector extends ConsumerWidget {
  const _MoodSelector({
    required this.currentMood,
    required this.onMoodChanged,
  });

  final PrisvaMood currentMood;
  final ValueChanged<PrisvaMood> onMoodChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final moods = PrisvaMood.values;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Mood', style: tokens.titleCard.copyWith(fontSize: 14)),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: moods.map((mood) {
              final selected = mood == currentMood;
              final moodTokens = PrisvaTokens.resolve(
                brightness: Brightness.dark,
                mood: mood,
              );
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: GestureDetector(
                  onTap: () => onMoodChanged(mood),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(tokens.radiusCard),
                      border: Border.all(
                        color: selected
                            ? moodTokens.accentPrimary
                            : tokens.borderHairline,
                        width: selected ? 2 : 1,
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          moodTokens.surfaceElevated,
                          moodTokens.surface,
                        ],
                      ),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: moodTokens.accentPrimary
                                    .withValues(alpha: 0.3),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _moodIcon(mood),
                          size: 28,
                          color: moodTokens.accentPrimary,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          mood.name.toUpperCase(),
                          style: tokens.badgeMicro.copyWith(
                            color: moodTokens.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  IconData _moodIcon(PrisvaMood mood) {
    switch (mood) {
      case PrisvaMood.platinum:
        return Icons.ac_unit_rounded;
      case PrisvaMood.bronze:
        return Icons.wb_sunny_rounded;
      case PrisvaMood.emerald:
        return Icons.eco_rounded;
      case PrisvaMood.crimson:
        return Icons.local_fire_department_rounded;
    }
  }
}

/// Toggle row for settings
class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: tokens.bodyPrimary),
              Text(subtitle, style: tokens.metaLabel.copyWith(color: tokens.textSecondary)),
            ],
          ),
        ),
        Switch.adaptive(
          value: value,
          onChanged: onChanged,
          activeThumbColor: tokens.accentPrimary,
          activeTrackColor: tokens.accentPrimary.withValues(alpha: 0.3),
        ),
      ],
    );
  }
}

/// Choice row with dropdown/selection
class _ChoiceRow<T> extends StatelessWidget {
  const _ChoiceRow({
    required this.label,
    required this.subtitle,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String subtitle;
  final T value;
  final List<T> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: tokens.bodyPrimary),
                  Text(subtitle, style: tokens.metaLabel.copyWith(color: tokens.textSecondary)),
                ],
              ),
            ),
            DropdownButton<T>(
              value: value,
              underline: const SizedBox(),
              dropdownColor: tokens.surfaceElevated,
              style: tokens.bodyPrimary.copyWith(color: tokens.textPrimary),
              onChanged: (v) => v != null ? onChanged(v) : null,
              items: options
                  .map((e) => DropdownMenuItem(value: e, child: Text(e.toString())))
                  .toList(),
            ),
          ],
        ),
      ],
    );
  }
}

/// Simple info row
class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      children: [
        Text(label, style: tokens.bodyPrimary.copyWith(color: tokens.textSecondary)),
        const Spacer(),
        Text(value, style: tokens.bodyPrimary),
      ],
    );
  }
}

/// Bottom sheet entry point for settings
Future<void> showGlassSettingsDrawer(BuildContext context) async {
  final navigator = Navigator.of(context);
  await navigator.push(
    _GlassSettingsDrawerRoute(),
  );
}

class _GlassSettingsDrawerRoute extends PageRouteBuilder<void> {
  _GlassSettingsDrawerRoute()
      : super(
          pageBuilder: (context, animation, secondaryAnimation) =>
              const _GlassSettingsDrawerContent(),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          opaque: false,
          barrierColor: Colors.transparent,
        );
}

class _GlassSettingsDrawerContent extends ConsumerStatefulWidget {
  const _GlassSettingsDrawerContent();

  @override
  ConsumerState<_GlassSettingsDrawerContent> createState() =>
      _GlassSettingsDrawerContentState();
}

class _GlassSettingsDrawerContentState
    extends ConsumerState<_GlassSettingsDrawerContent> {
  bool _isOpen = true;

  void _close() {
    setState(() => _isOpen = false);
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return GlassSettingsDrawer(isOpen: _isOpen, onClose: _close);
  }
}