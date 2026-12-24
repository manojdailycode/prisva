import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/firebase/prisva_firebase_service.dart';
import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

/// Displays the Apple HIG medium-detent Release Alerts Sign-In Half-Sheet.
Future<void> showReleaseAlertsSignInSheet(
  BuildContext context, {
  required MediaItem item,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (ctx) => _ReleaseAlertsSignInSheet(item: item),
  );
}

class _ReleaseAlertsSignInSheet extends ConsumerWidget {
  const _ReleaseAlertsSignInSheet({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final releaseDateText = item.formattedReleaseBadge();
    final account = ref.watch(accountSessionProvider);
    final isAlreadySignedIn = account.isSignedIn;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: GlassContainer(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.radiusHero),
          ),
          fillColor: tokens.surfaceElevated.withValues(
            alpha: tokens.isDark ? 0.90 : 0.95,
          ),
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterMd,
            tokens.gutterLg,
            bottomInset + tokens.gutterXl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag grabber + right close circle
              SizedBox(
                height: 48,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: tokens.textMuted.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: GlassCircleButton(
                        size: 36,
                        icon: Icons.close_rounded,
                        semanticLabel: 'Close release alert prompt',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: tokens.gutterXs),
              // Frosted Glass Bell + Prism Icon
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          tokens.accentPrimary.withValues(alpha: 0.20),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                  GlassContainer(
                    width: 64,
                    height: 64,
                    borderRadius: BorderRadius.circular(tokens.radiusSheet),
                    child: Icon(
                      Icons.notifications_active_rounded,
                      size: 28,
                      color: tokens.accentPrimary,
                    ),
                  ),
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: tokens.accentPrimary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: tokens.surfaceElevated,
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        Icons.change_history_rounded,
                        size: 13,
                        color: tokens.onAccent,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: tokens.gutterLg),
              Text(
                isAlreadySignedIn
                    ? 'Sync Release Alert to Cloud'
                    : 'Get Notified on Release Day',
                textAlign: TextAlign.center,
                style: tokens.titleSection,
              ),
              SizedBox(height: tokens.gutterSm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  isAlreadySignedIn
                      ? 'Save \'${item.title}\' ($releaseDateText) to your Prisva Cloud account (${account.email.isEmpty ? account.displayName : account.email}) across all devices.'
                      : 'Sign in with Prisva Cloud to receive push notifications the moment \'${item.title}\' releases on $releaseDateText.',
                  textAlign: TextAlign.center,
                  style: tokens.bodyPrimary.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ),
              SizedBox(height: tokens.gutterXl),
              SizedBox(
                width: double.infinity,
                child: GlassPillButton(
                  label: isAlreadySignedIn
                      ? 'Enable Cloud Release Alert'
                      : 'Sign In with Google / Account',
                  icon: isAlreadySignedIn
                      ? Icons.cloud_done_outlined
                      : Icons.account_circle_outlined,
                  isPrimary: true,
                  onTap: () async {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    final firebase = ref.read(firebaseSyncServiceProvider);
                    final isSignedIn = ref
                        .read(accountSessionProvider)
                        .isSignedIn;
                    if (!isSignedIn && firebase.isReady) {
                      final outcome = await ref
                          .read(accountSessionProvider.notifier)
                          .signInWithGoogle();
                      if (!outcome.success) {
                        if (!context.mounted) return;
                        if (!outcome.cancelled) {
                          PrisvaToast.showWithMessenger(
                            messenger,
                            tokens: tokens,
                            message:
                                outcome.errorMessage ??
                                'Google Sign-In failed.',
                            icon: Icons.error_outline_rounded,
                            isError: true,
                          );
                        }
                        return;
                      }
                    }
                    if (!context.mounted) return;
                    final notifGranted = await ref
                        .read(prisvaPermissionServiceProvider)
                        .ensurePermission(
                          context,
                          PrisvaPermissionScope.notifications,
                          optionalFeature: true,
                        );
                    await ref
                        .read(notificationsControllerProvider.notifier)
                        .enableReminder(item, withCloudSync: true);
                    ref.invalidate(permissionsStatusProvider);
                    if (!context.mounted) return;
                    Navigator.of(context).pop();
                    PrisvaToast.showWithMessenger(
                      messenger,
                      tokens: tokens,
                      message: notifGranted
                          ? 'Cloud release alert active for ${item.title} ($releaseDateText)'
                          : 'Cloud reminder saved for ${item.title} (in-app Inbox only)',
                      icon: Icons.notifications_active_rounded,
                    );
                  },
                ),
              ),
              if (!isAlreadySignedIn) ...[
                SizedBox(height: tokens.gutterXs),
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    context.push('/signin');
                  },
                  child: Text(
                    'Use Email / Password instead',
                    textAlign: TextAlign.center,
                    style: tokens.metaLabel.copyWith(
                      color: tokens.accentPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              SizedBox(height: tokens.gutterSm),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.gutterMd,
                    vertical: tokens.gutterSm,
                  ),
                ),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  final notifGranted = await ref
                      .read(prisvaPermissionServiceProvider)
                      .ensurePermission(
                        context,
                        PrisvaPermissionScope.notifications,
                        optionalFeature: true,
                      );
                  await ref
                      .read(notificationsControllerProvider.notifier)
                      .enableReminder(item, withCloudSync: false);
                  ref.invalidate(permissionsStatusProvider);
                  if (!context.mounted) return;
                  Navigator.of(context).pop();
                  PrisvaToast.showWithMessenger(
                    messenger,
                    tokens: tokens,
                    message: notifGranted
                        ? 'Device reminder set for ${item.title} ($releaseDateText)'
                        : 'Saved ${item.title} reminder to your in-app Inbox',
                    icon: Icons.notifications_active_outlined,
                  );
                },
                child: Text(
                  'Remind on this device only (No Cloud Sync)',
                  textAlign: TextAlign.center,
                  style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
