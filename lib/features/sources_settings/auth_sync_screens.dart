import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:prisva_app/core/firebase/prisva_firebase_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/data/metadata/anilist_account_service.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

/// Prisva Sign-In & Cloud Sync Screen (`S1`) — zero forced login wall.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isCreateAccount = false;
  bool _obscurePassword = true;
  bool _isBusy = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          topInset + tokens.gutterMd,
          tokens.gutterLg,
          bottomInset + tokens.gutterXl,
        ),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: GlassCircleButton(
                size: 44,
                icon: Icons.close_rounded,
                semanticLabel: 'Close sign in',
                onTap: () =>
                    context.canPop() ? context.pop() : context.go('/home'),
              ),
            ),
            SizedBox(height: tokens.gutterLg),
            GlassContainer(
              width: 72,
              height: 72,
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              padding: const EdgeInsets.all(14),
              child: Image.asset(
                'assets/icon/icon_foreground.png',
                fit: BoxFit.contain,
              ),
            ),
            SizedBox(height: tokens.gutterLg),
            Text(
              'Sync Your Cinema',
              textAlign: TextAlign.center,
              style: tokens.displayHero,
            ),
            SizedBox(height: tokens.gutterXs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                'Back up your Watchlist, History, and custom Sources across devices with Prisva Cloud.',
                textAlign: TextAlign.center,
                style: tokens.bodyPrimary.copyWith(color: tokens.textSecondary),
              ),
            ),
            SizedBox(height: tokens.gutterXl),
            SizedBox(
              width: double.infinity,
              child: GlassPillButton(
                label: _isBusy ? 'Connecting…' : 'Continue with Google',
                icon: Icons.account_circle_outlined,
                isPrimary: true,
                onTap: () {
                  if (!_isBusy) _handleGoogleSignIn();
                },
              ),
            ),
            SizedBox(height: tokens.gutterLg),
            Text(
              'or continue with email',
              style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
            ),
            SizedBox(height: tokens.gutterMd),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                border: Border.all(color: tokens.borderHairline),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModeTabPill(
                      label: 'Sign In',
                      selected: !_isCreateAccount,
                      onTap: () => setState(() => _isCreateAccount = false),
                    ),
                  ),
                  Expanded(
                    child: _ModeTabPill(
                      label: 'Create Account',
                      selected: _isCreateAccount,
                      onTap: () => setState(() => _isCreateAccount = true),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: tokens.gutterMd),
            if (_isCreateAccount) ...[
              TextField(
                controller: _nameController,
                textInputAction: TextInputAction.next,
                style: tokens.bodyPrimary,
                decoration: InputDecoration(
                  hintText: 'Display name (optional)',
                  filled: true,
                  fillColor: tokens.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    borderSide: BorderSide(color: tokens.borderHairline),
                  ),
                ),
              ),
              SizedBox(height: tokens.gutterSm),
            ],
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              style: tokens.bodyPrimary,
              decoration: InputDecoration(
                hintText: 'Email address',
                filled: true,
                fillColor: tokens.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusCard),
                  borderSide: BorderSide(color: tokens.borderHairline),
                ),
              ),
            ),
            SizedBox(height: tokens.gutterSm),
            TextField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) {
                if (!_isBusy) _handleEmailSubmit();
              },
              style: tokens.bodyPrimary,
              decoration: InputDecoration(
                hintText: 'Password (min 6 chars)',
                filled: true,
                fillColor: tokens.surface,
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: tokens.textSecondary,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusCard),
                  borderSide: BorderSide(color: tokens.borderHairline),
                ),
              ),
            ),
            if (!_isCreateAccount)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _isBusy ? null : _handleForgotPassword,
                  child: Text(
                    'Forgot password?',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              )
            else
              SizedBox(height: tokens.gutterMd),
            SizedBox(
              width: double.infinity,
              child: GlassPillButton(
                label: _isBusy
                    ? 'Please wait…'
                    : (_isCreateAccount ? 'Create Prisva Account' : 'Sign In'),
                onTap: () {
                  if (!_isBusy) _handleEmailSubmit();
                },
              ),
            ),
            SizedBox(height: tokens.gutterMd),
            TextButton(
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/home'),
              child: Text(
                'Keep using Local Mode without an account',
                textAlign: TextAlign.center,
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
            ),
            Text(
              'Your local media & sources remain yours.',
              style: tokens.badgeMicro.copyWith(color: tokens.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() => _isBusy = true);
    final outcome = await ref
        .read(accountSessionProvider.notifier)
        .signInWithGoogle();
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (outcome.cancelled) return;
    if (!outcome.success) {
      _showMessage(
        outcome.errorMessage ?? 'Unable to complete Google Sign-In.',
        isError: true,
      );
      return;
    }

    _showMessage('Signed in as ${outcome.displayName}');
    context.canPop() ? context.pop() : context.go('/home');
  }

  Future<void> _handleEmailSubmit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (!email.contains('@') || !email.contains('.')) {
      _showMessage('Enter a valid email address.', isError: true);
      return;
    }
    if (password.length < 6) {
      _showMessage('Password must be at least 6 characters.', isError: true);
      return;
    }

    setState(() => _isBusy = true);
    final outcome = await ref
        .read(accountSessionProvider.notifier)
        .signInOrRegisterWithEmail(
          email: email,
          password: password,
          createAccount: _isCreateAccount,
          displayName: _nameController.text.trim(),
        );
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (!outcome.success) {
      _showMessage(
        outcome.errorMessage ?? 'Authentication failed.',
        isError: true,
      );
      return;
    }

    _showMessage(
      _isCreateAccount
          ? 'Welcome to Prisva Cloud, ${outcome.displayName}'
          : 'Welcome back, ${outcome.displayName}',
    );
    context.canPop() ? context.pop() : context.go('/home');
  }

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();
    if (!email.contains('@')) {
      _showMessage('Enter your email address first to reset password.');
      return;
    }
    setState(() => _isBusy = true);
    final error = await ref
        .read(accountSessionProvider.notifier)
        .sendPasswordReset(email);
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (error != null) {
      _showMessage(error, isError: true);
    } else {
      _showMessage('Password reset email sent to $email');
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    PrisvaToast.show(
      context,
      message,
      icon: isError
          ? Icons.error_outline_rounded
          : Icons.check_circle_outline_rounded,
      isError: isError,
    );
  }
}

class _ModeTabPill extends StatelessWidget {
  const _ModeTabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? tokens.accentPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokens.metaLabel.copyWith(
            fontWeight: FontWeight.w600,
            color: selected ? tokens.onAccent : tokens.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// After-Login Account & Cloud Sync Hub (`S2`).
class AccountCloudSyncScreen extends ConsumerStatefulWidget {
  const AccountCloudSyncScreen({super.key});

  @override
  ConsumerState<AccountCloudSyncScreen> createState() =>
      _AccountCloudSyncScreenState();
}

class _AccountCloudSyncScreenState
    extends ConsumerState<AccountCloudSyncScreen> {
  bool _isBusy = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final account = ref.watch(accountSessionProvider);
    final pendingSyncRetry = ref.watch(cloudSyncPendingRetryProvider);
    final controller = ref.read(accountSessionProvider.notifier);
    final firebaseReady = ref.watch(firebaseSyncServiceProvider).isReady;
    final libState = ref.watch(libraryControllerProvider);
    final sourcesCount = ref.watch(sourcesControllerProvider).length;
    final alertsCount = ref
        .watch(notificationsControllerProvider)
        .items
        .where(
          (i) =>
              i.category == NotificationCategory.upcoming && i.isReminderActive,
        )
        .length;
    final anilist = ref.watch(anilistAccountControllerProvider);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        title: Text('Account & Sync', style: tokens.titleSection),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          MediaQuery.paddingOf(context).bottom + tokens.gutterXl + 16,
        ),
        children: [
          Container(
            padding: EdgeInsets.all(tokens.gutterLg),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: tokens.accentPrimary,
                  child: Text(
                    account.displayName.isNotEmpty
                        ? account.displayName[0].toUpperCase()
                        : 'P',
                    style: tokens.titleSection.copyWith(color: tokens.onAccent),
                  ),
                ),
                SizedBox(width: tokens.gutterMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(account.displayName, style: tokens.titleCard),
                      Text(
                        account.email.isEmpty
                            ? 'Prisva Account'
                            : account.email,
                        style: tokens.metaLabel.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        pendingSyncRetry
                            ? 'Sync Retry Needed'
                            : account.lastSyncedLabel,
                        style: tokens.badgeMicro.copyWith(
                          color: pendingSyncRetry
                              ? tokens.warning
                              : (firebaseReady
                                    ? tokens.success
                                    : tokens.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
                GlassCircleButton(
                  size: 42,
                  icon: Icons.sync_rounded,
                  semanticLabel: 'Sync now',
                  onTap: () async {
                    if (_isBusy) return;
                    setState(() => _isBusy = true);
                    await controller.syncNow();
                    if (!context.mounted) return;
                    setState(() => _isBusy = false);
                    PrisvaToast.show(
                      context,
                      'Cloud library & preferences synced',
                      icon: Icons.cloud_done_rounded,
                    );
                  },
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterMd),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.gutterLg,
              vertical: tokens.gutterMd,
            ),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _SyncMetricItem(
                  label: 'Watchlist',
                  count: libState.entries.length,
                ),
                _SyncMetricItem(
                  label: 'History',
                  count: libState.history.length,
                ),
                _SyncMetricItem(label: 'Sources', count: sourcesCount),
                _SyncMetricItem(label: 'Alerts', count: alertsCount),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text('Cloud Sync Scope', style: tokens.titleSection),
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
                  title: Text(
                    'Watchlist & Library Status',
                    style: tokens.titleCard,
                  ),
                  value: account.syncWatchlist,
                  onChanged: (v) => controller.setSyncToggles(watchlist: v),
                ),
                Divider(height: 1, color: tokens.borderHairline),
                SwitchListTile.adaptive(
                  title: Text(
                    'Watch History & Resume Times',
                    style: tokens.titleCard,
                  ),
                  value: account.syncHistory,
                  onChanged: (v) => controller.setSyncToggles(history: v),
                ),
                Divider(height: 1, color: tokens.borderHairline),
                SwitchListTile.adaptive(
                  title: Text(
                    'Sources & App Preferences',
                    style: tokens.titleCard,
                  ),
                  value: account.syncSources,
                  onChanged: (v) => controller.setSyncToggles(sources: v),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text('External Trackers', style: tokens.titleSection),
          SizedBox(height: tokens.gutterSm),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(
                Icons.auto_awesome_rounded,
                color: tokens.accentPrimary,
              ),
              title: Text('AniList Account', style: tokens.titleCard),
              subtitle: Text(
                anilist.isConnected
                    ? (anilist.hasWriteToken
                          ? '@${anilist.username} · Two-Way Sync (${anilist.syncedAnimeCount} Anime)'
                          : '@${anilist.username} · Read Sync (${anilist.syncedAnimeCount} Anime)')
                    : 'Import your anime list & sync episode progress',
                style: tokens.metaLabel.copyWith(
                  color: anilist.isConnected
                      ? tokens.success
                      : tokens.textSecondary,
                ),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _showAniListConnectSheet(context),
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.backup_outlined,
                    color: tokens.accentPrimary,
                  ),
                  title: Text(
                    'Backup & Restore (.json)',
                    style: tokens.titleCard,
                  ),
                  subtitle: Text(
                    'Export or import local library & watch history',
                    style: tokens.metaLabel,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/settings/privacy'),
                ),
                Divider(height: 1, color: tokens.borderHairline),
                ListTile(
                  title: Text(
                    'Sign Out',
                    textAlign: TextAlign.center,
                    style: tokens.titleCard,
                  ),
                  onTap: _isBusy
                      ? null
                      : () async {
                          await controller.signOut();
                          if (context.mounted) context.pop();
                        },
                ),
                Divider(height: 1, color: tokens.borderHairline),
                ListTile(
                  title: Text(
                    'Delete Cloud Account',
                    textAlign: TextAlign.center,
                    style: tokens.titleCard.copyWith(color: tokens.danger),
                  ),
                  onTap: _isBusy ? null : () => _confirmDeleteAccount(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final tokens = context.tokens;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tokens.surfaceElevated,
        title: Text('Delete Cloud Account?', style: tokens.titleSection),
        content: Text(
          'This removes your synced Watchlist, History, Sources, and Alerts from Firebase Cloud. Local device files stay untouched.',
          style: tokens.bodyPrimary.copyWith(color: tokens.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Delete', style: TextStyle(color: tokens.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isBusy = true);
    final error = await ref
        .read(accountSessionProvider.notifier)
        .deleteCloudAccount();
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (error != null) {
      PrisvaToast.show(
        this.context,
        error,
        icon: Icons.error_outline_rounded,
        isError: true,
      );
      return;
    }
    if (mounted) Navigator.of(this.context).maybePop();
  }

  Future<void> _showAniListConnectSheet(BuildContext context) {
    final tokens = context.tokens;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: tokens.scrimTop,
      builder: (_) => const _AniListConnectSheet(),
    );
  }
}

class _AniListConnectSheet extends ConsumerStatefulWidget {
  const _AniListConnectSheet();

  @override
  ConsumerState<_AniListConnectSheet> createState() =>
      _AniListConnectSheetState();
}

class _AniListConnectSheetState extends ConsumerState<_AniListConnectSheet> {
  final _userController = TextEditingController();
  final _tokenController = TextEditingController();
  bool _showTokenField = false;

  @override
  void initState() {
    super.initState();
    final existing = ref.read(anilistAccountControllerProvider).username;
    if (existing.isNotEmpty) {
      _userController.text = existing;
    }
  }

  @override
  void dispose() {
    _userController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final anilist = ref.watch(anilistAccountControllerProvider);
    final controller = ref.read(anilistAccountControllerProvider.notifier);
    final bottomInset =
        MediaQuery.viewInsetsOf(context).bottom +
        MediaQuery.paddingOf(context).bottom;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: GlassContainer(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.radiusHero),
          ),
          fillColor: tokens.surfaceElevated.withValues(
            alpha: tokens.isDark ? 0.94 : 0.97,
          ),
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterMd,
            tokens.gutterLg,
            bottomInset + tokens.gutterXl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'AniList Account Sync',
                      style: tokens.titleSection,
                    ),
                  ),
                  GlassCircleButton(
                    size: 36,
                    icon: Icons.close_rounded,
                    semanticLabel: 'Close AniList sheet',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              SizedBox(height: tokens.gutterXs),
              Text(
                anilist.isConnected
                    ? 'Connected as @${anilist.username} (${anilist.syncedAnimeCount} Anime synced into Library).'
                    : 'Connect your AniList username to import Watching, Planning & Completed anime lists into Prisva.',
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
              SizedBox(height: tokens.gutterMd),
              if (anilist.lastSyncMessage != null) ...[
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(tokens.gutterMd),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Text(
                    anilist.lastSyncMessage!,
                    style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
                  ),
                ),
                SizedBox(height: tokens.gutterMd),
              ],
              TextField(
                controller: _userController,
                style: tokens.bodyPrimary,
                decoration: InputDecoration(
                  hintText: 'AniList username (e.g. alex_anime)',
                  filled: true,
                  fillColor: tokens.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    borderSide: BorderSide(color: tokens.borderHairline),
                  ),
                ),
              ),
              SizedBox(height: tokens.gutterSm),
              InkWell(
                onTap: () => setState(() => _showTokenField = !_showTokenField),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        _showTokenField
                            ? Icons.expand_less_rounded
                            : Icons.key_outlined,
                        size: 18,
                        color: tokens.accentPrimary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          anilist.hasWriteToken
                              ? 'Two-Way OAuth Token active (encrypted in Vault)'
                              : 'Optional: Add OAuth Token for Two-Way Progress Sync',
                          style: tokens.metaLabel.copyWith(
                            color: tokens.accentPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_showTokenField) ...[
                SizedBox(height: tokens.gutterXs),
                TextField(
                  controller: _tokenController,
                  obscureText: true,
                  style: tokens.bodyPrimary,
                  decoration: InputDecoration(
                    hintText: 'Paste AniList Bearer Token',
                    filled: true,
                    fillColor: tokens.surface,
                    suffixIcon: IconButton(
                      tooltip: 'Open AniList Developer Settings',
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      onPressed: () => launchUrl(
                        AniListAccountService.oauthDeveloperUrl,
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(tokens.radiusCard),
                      borderSide: BorderSide(color: tokens.borderHairline),
                    ),
                  ),
                ),
              ],
              SizedBox(height: tokens.gutterLg),
              SizedBox(
                width: double.infinity,
                child: GlassPillButton(
                  label: anilist.isSyncing
                      ? 'Syncing AniList…'
                      : (anilist.isConnected
                            ? 'Sync Anime List Now'
                            : 'Connect & Sync Anime List'),
                  icon: Icons.sync_rounded,
                  isPrimary: true,
                  onTap: () async {
                    if (anilist.isSyncing) return;
                    final ok = await controller.connectAndSync(
                      username: _userController.text.trim(),
                      accessToken: _tokenController.text.trim(),
                    );
                    if (!context.mounted) return;
                    if (ok) {
                      PrisvaToast.show(
                        context,
                        'AniList anime library synced ✓',
                        icon: Icons.check_circle_outline_rounded,
                      );
                    }
                  },
                ),
              ),
              if (anilist.isConnected) ...[
                SizedBox(height: tokens.gutterSm),
                Center(
                  child: TextButton(
                    onPressed: () async {
                      await controller.disconnect();
                      if (!context.mounted) return;
                      Navigator.of(context).pop();
                      PrisvaToast.show(
                        context,
                        'Disconnected AniList tracker',
                        icon: Icons.link_off_rounded,
                      );
                    },
                    child: Text(
                      'Disconnect AniList Account',
                      style: tokens.metaLabel.copyWith(color: tokens.danger),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncMetricItem extends StatelessWidget {
  const _SyncMetricItem({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$count',
          style: tokens.titleSection.copyWith(color: tokens.accentPrimary),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: tokens.badgeMicro.copyWith(color: tokens.textSecondary),
        ),
      ],
    );
  }
}
