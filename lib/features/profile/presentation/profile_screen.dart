import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/eden_brand_icon.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/providers/authentication_providers.dart';
import '../../../app/providers/notification_providers.dart';
import '../../../app/providers/profile_providers.dart';
import '../../../core/constants/app_config.dart';
import '../../../features/authentication/domain/authentication_state.dart';
import '../../../features/study/data/user_study_repository.dart';
import '../domain/profile.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _isUpdatingAvatar = false;

  @override
  Widget build(BuildContext context) {
    final unreadNotifications =
        ref.watch(profileUnreadNotificationCountProvider);
    final authState = ref.watch(authenticationStateProvider);
    if (authState.status != AuthenticationStatus.authenticated ||
        authState.user == null) {
      return _SignedOutProfile(
        unreadNotifications: unreadNotifications,
        onSignIn: () => context.push('/auth/login'),
      );
    }

    final profile = ref.watch(profileProvider);
    final user = authState.user!;
    final studySummary = ref.watch(profileStudySummaryProvider);
    void retryStudySummary() => ref.invalidate(profileStudySummaryProvider);

    final fallbackProfile = Profile(
      id: user.id ?? '',
      email: user.email,
      displayName: user.displayName,
      role: 'unknown',
      accountStatus: 'unknown',
    );

    Widget showProfile(Profile? value) {
      final currentProfile = value ?? fallbackProfile;
      return _SignedInProfile(
        profile: currentProfile,
        email: user.email,
        unreadNotifications: unreadNotifications,
        studySummary: studySummary,
        isUpdatingAvatar: _isUpdatingAvatar,
        onAvatarChanged: _pickAvatar,
        onRemoveAvatar:
            currentProfile.avatarUrl == null ? null : () => _removeAvatar(),
        onEditName: () => _editDisplayName(context, currentProfile.displayName),
        onEditEmail: () => _editEmail(context, user.email),
        onSecurity: () => _showSecurity(context, user.email),
        onSignOut: () => _signOut(context),
        onRetryStudySummary: retryStudySummary,
      );
    }

    return profile.when(
      loading: () => const _ProfileLoading(),
      error: (_, __) => showProfile(null),
      data: showProfile,
    );
  }

  Future<void> _editDisplayName(
      BuildContext context, String? currentName) async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _EditDisplayNameDialog(
        currentName: currentName,
        onSave: (name) =>
            ref.read(profileProvider.notifier).updateDisplayName(name),
      ),
    );
    if (updated == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your Eden profile was updated.')));
    }
  }

  Future<void> _editEmail(BuildContext context, String currentEmail) async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _EditEmailDialog(
        currentEmail: currentEmail,
        onSave: (email) =>
            ref.read(authenticationStateProvider.notifier).updateEmail(email),
      ),
    );
    if (updated == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Email update submitted. Check your inbox to confirm the change if prompted.',
          ),
        ),
      );
    }
  }

  Future<void> _signOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out of Eden?'),
        content: const Text(
            'Your local study remains on this device. You can sign back in any time.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Sign out')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(authenticationStateProvider.notifier).signOut();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Unable to sign out. Please try again.')));
      }
    }
  }

  Future<void> _pickAvatar() async {
    if (_isUpdatingAvatar) return;
    try {
      final image = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          imageQuality: 85,
          maxWidth: 1024,
          maxHeight: 1024);
      if (image == null || !mounted) return;
      setState(() => _isUpdatingAvatar = true);
      await ref
          .read(profileProvider.notifier)
          .uploadAvatar(fileName: image.name, bytes: await image.readAsBytes());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profile photo updated.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Profile photo could not be updated. Try again.')));
      }
    } finally {
      if (mounted && _isUpdatingAvatar) {
        setState(() => _isUpdatingAvatar = false);
      }
    }
  }

  Future<void> _removeAvatar() async {
    if (_isUpdatingAvatar) return;
    setState(() => _isUpdatingAvatar = true);
    try {
      await ref.read(profileProvider.notifier).removeAvatar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profile photo removed.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Profile photo could not be removed. Try again.')));
      }
    } finally {
      if (mounted) setState(() => _isUpdatingAvatar = false);
    }
  }

  Future<void> _showSecurity(BuildContext context, String currentEmail) async {
    await showDialog<void>(
        context: context,
        builder: (_) => _AccountSecurityDialog(
            currentEmail: currentEmail,
            onEmailUpdate: (email) => ref
                .read(authenticationStateProvider.notifier)
                .updateEmail(email),
            onPasswordUpdate: (password) => ref
                .read(authenticationStateProvider.notifier)
                .updatePassword(password)));
  }
}

class _ProfileLoading extends StatelessWidget {
  const _ProfileLoading();

  @override
  Widget build(BuildContext context) => Center(
        child: Semantics(
          container: true,
          liveRegion: true,
          label: 'Loading your Eden profile',
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Loading your profile...'),
            ],
          ),
        ),
      );
}

class _SignedOutProfile extends StatelessWidget {
  const _SignedOutProfile({
    required this.unreadNotifications,
    required this.onSignIn,
  });

  final int unreadNotifications;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
        children: [
          _CenteredContent(
            child: Column(
              children: [
                _AvatarFallback(initials: '?', size: 76),
                const SizedBox(height: 20),
                Text('Your Eden profile',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                const Text(
                    'Sign in to keep your personal study connected across Eden.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 24),
                FilledButton.icon(
                    onPressed: onSignIn,
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('Sign in')),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _ProfileSection(
            title: 'Your Eden',
            children: [
              _ActionTile(
                key: const ValueKey('profileLearningCenterTile'),
                icon: const Icon(Icons.local_library_outlined),
                title: 'Eden Learning Center',
                subtitle:
                    'Discover Christian books, Bible study resources, and educational materials.',
                onTap: () => context.push('/learning-center'),
              ),
              _ActionTile(
                key: const ValueKey('profileNotificationsTile'),
                icon: const Icon(Icons.notifications_none_rounded),
                title: 'Notifications',
                subtitle: unreadNotifications == 0
                    ? 'You are all caught up'
                    : '$unreadNotifications unread notification${unreadNotifications == 1 ? '' : 's'}',
                onTap: () => context.push('/notifications'),
                trailing: unreadNotifications > 0
                    ? _NotificationBadge(count: unreadNotifications)
                    : null,
              ),
            ],
          ),
        ],
      );
}

class _SignedInProfile extends StatelessWidget {
  const _SignedInProfile(
      {required this.profile,
      required this.email,
      required this.unreadNotifications,
      required this.studySummary,
      required this.isUpdatingAvatar,
      required this.onEditName,
      required this.onEditEmail,
      required this.onSignOut,
      required this.onAvatarChanged,
      required this.onRemoveAvatar,
      required this.onSecurity,
      required this.onRetryStudySummary});

  final Profile profile;
  final String email;
  final int unreadNotifications;
  final AsyncValue<UserStudySummary> studySummary;
  final bool isUpdatingAvatar;
  final VoidCallback onEditName;
  final VoidCallback onEditEmail;
  final Future<void> Function() onSignOut;
  final VoidCallback onAvatarChanged;
  final VoidCallback? onRemoveAvatar;
  final VoidCallback onSecurity;
  final VoidCallback onRetryStudySummary;

  @override
  Widget build(BuildContext context) {
    final name = profile.displayName?.trim();
    final displayName = name?.isNotEmpty == true ? name! : 'Your Eden profile';
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        _CenteredContent(
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: 'Profile identity',
            child: Column(
              children: [
                _ProfileAvatar(
                    url: profile.avatarUrl,
                    initials: _initials(displayName),
                    isUpdating: isUpdatingAvatar,
                    onTap: onAvatarChanged,
                    onRemove: onRemoveAvatar),
                const SizedBox(height: 16),
                Text(displayName,
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(email,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (profile.accountStatus != 'unknown')
                      _StatusChip(
                          label: profile.accountStatusLabel,
                          icon: Icons.verified_user_outlined),
                    if (profile.role != 'unknown' && profile.role != 'customer')
                      _StatusChip(
                          label: profile.roleLabel,
                          icon: profile.isAdministrator
                              ? Icons.admin_panel_settings_outlined
                              : Icons.person_outline_rounded),
                  ],
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                    onPressed: onEditName,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit profile')),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        _ProfileSection(
          title: 'Account',
          children: [
            _InfoTile(
                icon: Icons.badge_outlined,
                title: 'Display name',
                subtitle: name?.isNotEmpty == true ? name! : 'Not set',
                onTap: onEditName),
            _InfoTile(
                icon: Icons.alternate_email_rounded,
                title: 'Email address',
                subtitle: email,
                onTap: onEditEmail),
            _InfoTile(
                icon: Icons.lock_outline_rounded,
                title: 'Account security',
                subtitle: 'Change email or password',
                onTap: onSecurity),
            if (profile.accountStatus != 'unknown')
              _InfoTile(
                  icon: Icons.shield_outlined,
                  title: 'Account status',
                  subtitle: profile.accountStatusLabel),
          ],
        ),
        const SizedBox(height: 16),
        _ProfileStudyOverview(
          summary: studySummary,
          onRetry: onRetryStudySummary,
        ),
        const SizedBox(height: 16),
        _ProfileSection(
          title: 'Your Eden',
          children: [
            _ActionTile(
              key: const ValueKey('profileBibleStudyTile'),
              icon: const Icon(Icons.menu_book_outlined),
              title: 'Bible study',
              subtitle: 'Return to your Scripture workspace',
              onTap: () => context.go('/bible'),
            ),
            _ActionTile(
              key: const ValueKey('profileEdenAiTile'),
              icon: const EdenBrandIcon(),
              title: 'Eden AI',
              subtitle: 'Explore Scripture with the Eden assistant',
              onTap: () => context.go('/eden-ai'),
            ),
            _ActionTile(
              key: const ValueKey('profileLearningCenterTile'),
              icon: const Icon(Icons.local_library_outlined),
              title: 'Eden Learning Center',
              subtitle:
                  'Discover Christian books, Bible study resources, and educational materials.',
              onTap: () => context.push('/learning-center'),
            ),
            _ActionTile(
              key: const ValueKey('profileNotificationsTile'),
              icon: const Icon(Icons.notifications_none_rounded),
              title: 'Notifications',
              subtitle: unreadNotifications == 0
                  ? 'You are all caught up'
                  : '$unreadNotifications unread notification${unreadNotifications == 1 ? '' : 's'}',
              onTap: () => context.push('/notifications'),
              trailing: unreadNotifications > 0
                  ? _NotificationBadge(count: unreadNotifications)
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 16),
        _ProfileSection(
          title: 'Preferences',
          children: [
            _ActionTile(
              key: const ValueKey('profileSettingsTile'),
              icon: const Icon(Icons.tune_rounded),
              title: 'Settings',
              subtitle: 'Theme, Bible reading, and device preferences',
              onTap: () => context.go('/settings'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _ProfileSection(
          title: 'About Eden',
          children: [
            _InfoTile(
                icon: Icons.info_outline_rounded,
                title: 'Eden Bible',
                subtitle: 'Version ${AppConfig.appVersion}'),
            _ActionTile(
              icon: const Icon(Icons.contact_support_outlined),
              title: 'Help and support',
              subtitle: 'Contact Awakening Christian Gathering',
              onTap: () => context.push('/contact'),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _SignOutButton(onSignOut: onSignOut),
      ],
    );
  }
}

class _NotificationBadge extends StatelessWidget {
  const _NotificationBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$count unread notifications',
        child: Badge(
          label: Text(count > 99 ? '99+' : '$count'),
        ),
      );
}

class _ProfileStudyOverview extends StatelessWidget {
  const _ProfileStudyOverview({
    required this.summary,
    required this.onRetry,
  });

  final AsyncValue<UserStudySummary> summary;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _ProfileSection(
      title: 'Study overview',
      children: [
        summary.when(
          loading: () => Semantics(
            liveRegion: true,
            label: 'Loading study summary',
            child: const ListTile(
              leading: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              title: Text('Loading study summary...'),
            ),
          ),
          error: (_, __) => Column(
            children: [
              const ListTile(
                leading: Icon(Icons.cloud_off_outlined),
                title: Text('Study summary unavailable'),
                subtitle: Text(
                    'Your saved study data remains available in the study workspace.'),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ),
            ],
          ),
          data: (value) => Column(
            children: [
              _StudyCount(
                icon: Icons.bookmarks_outlined,
                label: 'Bookmarks',
                value: value.bookmarkCount,
                route: '/study/bookmarks',
              ),
              _StudyCount(
                icon: Icons.highlight_outlined,
                label: 'Highlights',
                value: value.highlightCount,
                route: '/study/highlights',
              ),
              _StudyCount(
                icon: Icons.sticky_note_2_outlined,
                label: 'Notes',
                value: value.noteCount,
                route: '/study/notes',
              ),
              if (value.progress case final progress?) ...[
                const Divider(height: 1, indent: 64),
                ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: const Text('Continue reading'),
                  subtitle: Text(
                    '${progress.book} ${progress.chapter}'
                    '${progress.verse == null ? '' : ':${progress.verse}'}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.go(
                    Uri(
                      path: '/bible',
                      queryParameters: {
                        'book': progress.book,
                        'chapter': '${progress.chapter}',
                        if (progress.verse != null)
                          'verse': '${progress.verse}',
                      },
                    ).toString(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StudyCount extends StatelessWidget {
  const _StudyCount({
    required this.icon,
    required this.label,
    required this.value,
    required this.route,
  });

  final IconData icon;
  final String label;
  final int value;
  final String route;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(label),
        subtitle: Text('$value saved'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => context.go(route),
      );
}

class _CenteredContent extends StatelessWidget {
  const _CenteredContent({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680), child: child),
      );
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => _CenteredContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Semantics(
                header: true,
                child: Text(title,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).colorScheme.primary)),
              ),
            ),
            Card(
              child: Column(children: [
                for (var index = 0; index < children.length; index++) ...[
                  if (index > 0) const Divider(height: 1, indent: 64),
                  children[index]
                ]
              ]),
            ),
          ],
        ),
      );
}

class _InfoTile extends StatelessWidget {
  const _InfoTile(
      {required this.icon,
      required this.title,
      required this.subtitle,
      this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        onTap: onTap,
        trailing:
            onTap == null ? null : const Icon(Icons.chevron_right_rounded),
      );
}

class _ActionTile extends StatelessWidget {
  const _ActionTile(
      {super.key,
      required this.icon,
      required this.title,
      required this.subtitle,
      required this.onTap,
      this.trailing});

  final Widget icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: icon,
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: trailing ?? const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) =>
      Chip(avatar: Icon(icon, size: 17), label: Text(label));
}

class _SignOutButton extends StatefulWidget {
  const _SignOutButton({required this.onSignOut});

  final Future<void> Function() onSignOut;

  @override
  State<_SignOutButton> createState() => _SignOutButtonState();
}

class _SignOutButtonState extends State<_SignOutButton> {
  bool _isSigningOut = false;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _isSigningOut
              ? null
              : () async {
                  setState(() => _isSigningOut = true);
                  try {
                    await widget.onSignOut();
                  } finally {
                    if (mounted) setState(() => _isSigningOut = false);
                  }
                },
          icon: _isSigningOut
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.logout_rounded),
          label: Text(_isSigningOut ? 'Signing out...' : 'Sign out'),
        ),
      );
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar(
      {required this.url,
      required this.initials,
      required this.onTap,
      required this.isUpdating,
      this.onRemove});

  final String? url;
  final String initials;
  final VoidCallback onTap;
  final bool isUpdating;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(url ?? '');
    final hasSafeUrl =
        uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    final avatar = !hasSafeUrl
        ? _AvatarFallback(initials: initials, size: 96)
        : ClipOval(
            child: SizedBox.square(
              dimension: 96,
              child: Image.network(
                uri.toString(),
                fit: BoxFit.cover,
                semanticLabel: 'Profile photo',
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : _AvatarFallback(initials: initials, size: 96),
                errorBuilder: (context, error, stackTrace) =>
                    _AvatarFallback(initials: initials, size: 96),
              ),
            ),
          );
    return Stack(
      alignment: Alignment.center,
      children: [
        Semantics(
          button: true,
          enabled: !isUpdating,
          label: isUpdating ? 'Updating profile photo' : 'Change profile photo',
          hint: 'Double-tap to choose a profile photo.',
          onTap: isUpdating ? null : onTap,
          child: InkWell(
            onTap: isUpdating ? null : onTap,
            customBorder: const CircleBorder(),
            child: avatar,
          ),
        ),
        if (isUpdating)
          Semantics(
            liveRegion: true,
            label: 'Updating profile photo',
            child: const CircularProgressIndicator(),
          ),
        if (onRemove != null)
          Positioned(
            right: 0,
            bottom: 0,
            child: PopupMenuButton<String>(
              tooltip: 'Profile photo actions',
              enabled: !isUpdating,
              onSelected: (value) {
                if (value == 'remove') onRemove!();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'remove', child: Text('Remove photo'))
              ],
              child: SizedBox(
                width: 48,
                height: 48,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      shape: BoxShape.circle),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(
                      Icons.more_horiz,
                      size: 24,
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback({required this.initials, required this.size});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: size / 2,
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        child: Text(initials,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onPrimaryContainer)),
      );
}

class _EditDisplayNameDialog extends StatefulWidget {
  const _EditDisplayNameDialog(
      {required this.currentName, required this.onSave});

  final String? currentName;
  final Future<void> Function(String name) onSave;

  @override
  State<_EditDisplayNameDialog> createState() => _EditDisplayNameDialogState();
}

class _EditDisplayNameDialogState extends State<_EditDisplayNameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.currentName ?? '');
  final _formKey = GlobalKey<FormState>();
  String? _error;
  bool _isSaving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Edit display name'),
        content: Form(
          key: _formKey,
          child: TextFormField(
            controller: _controller,
            autofocus: true,
            maxLength: 80,
            textInputAction: TextInputAction.done,
            enabled: !_isSaving,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration:
                InputDecoration(labelText: 'Display name', errorText: _error),
            validator: (value) => Profile.normalizeDisplayName(value) == null
                ? 'Enter a name between 1 and 80 characters.'
                : null,
            onFieldSubmitted: _isSaving ? null : (_) => _save(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: _isSaving ? null : () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: _isSaving ? null : _save,
            icon: _isSaving
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.check_rounded),
            label: Text(_isSaving ? 'Saving' : 'Save'),
          ),
        ],
      );

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _error = null;
      _isSaving = true;
    });
    try {
      await widget.onSave(Profile.normalizeDisplayName(_controller.text)!);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = 'Unable to save your profile: $error';
        });
      }
    }
  }
}

class _EditEmailDialog extends StatefulWidget {
  const _EditEmailDialog({
    required this.currentEmail,
    required this.onSave,
  });

  final String currentEmail;
  final Future<void> Function(String email) onSave;

  @override
  State<_EditEmailDialog> createState() => _EditEmailDialogState();
}

class _EditEmailDialogState extends State<_EditEmailDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  String? _error;
  bool _isSaving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Edit email address'),
        content: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Current email: ${widget.currentEmail}'),
              const SizedBox(height: 12),
              TextFormField(
                controller: _controller,
                autofocus: true,
                enabled: !_isSaving,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'New email address',
                  helperText: 'You may need to confirm the new address.',
                ),
                validator: (value) {
                  final email = value?.trim() ?? '';
                  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                    return 'Enter a valid email address.';
                  }
                  if (email.toLowerCase() ==
                      widget.currentEmail.trim().toLowerCase()) {
                    return 'Enter a different email address.';
                  }
                  return null;
                },
                onFieldSubmitted: _isSaving ? null : (_) => _save(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: _isSaving ? null : _save,
            icon: _isSaving
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(_isSaving ? 'Saving' : 'Save'),
          ),
        ],
      );

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await widget.onSave(_controller.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = '$error';
        });
      }
    }
  }
}

class _AccountSecurityDialog extends StatefulWidget {
  const _AccountSecurityDialog(
      {required this.currentEmail,
      required this.onEmailUpdate,
      required this.onPasswordUpdate});

  final String currentEmail;
  final Future<void> Function(String email) onEmailUpdate;
  final Future<void> Function(String password) onPasswordUpdate;

  @override
  State<_AccountSecurityDialog> createState() => _AccountSecurityDialogState();
}

class _AccountSecurityDialogState extends State<_AccountSecurityDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  String? _message;
  bool _saving = false;
  bool _passwordVisible = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _updateEmail() async {
    final email = _emailController.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _message = 'Enter a valid email address.');
      return;
    }
    await _run(() => widget.onEmailUpdate(email),
        'Confirmation may be required for the new email address.');
  }

  Future<void> _updatePassword() async {
    final password = _passwordController.text;
    if (password.length < 8) {
      setState(() => _message = 'Password must be at least 8 characters.');
      return;
    }
    await _run(() => widget.onPasswordUpdate(password),
        'Password updated successfully.');
  }

  Future<void> _run(
      Future<void> Function() action, String successMessage) async {
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await action();
      if (mounted) setState(() => _message = successMessage);
    } catch (error) {
      if (mounted) setState(() => _message = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Account security'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_saving)
                Semantics(
                  liveRegion: true,
                  label: 'Updating account credentials',
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(),
                  ),
                ),
              Text('Current email: ${widget.currentEmail}'),
              const SizedBox(height: 16),
              TextField(
                controller: _emailController,
                enabled: !_saving,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                decoration:
                    const InputDecoration(labelText: 'New email address'),
              ),
              const SizedBox(height: 8),
              Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                      onPressed: _saving ? null : _updateEmail,
                      child: const Text('Update email'))),
              const Divider(),
              TextField(
                controller: _passwordController,
                enabled: !_saving,
                obscureText: !_passwordVisible,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(
                  labelText: 'New password',
                  helperText: 'Use at least 8 characters.',
                  suffixIcon: IconButton(
                    tooltip:
                        _passwordVisible ? 'Hide password' : 'Show password',
                    onPressed: _saving
                        ? null
                        : () => setState(
                            () => _passwordVisible = !_passwordVisible),
                    icon: Icon(_passwordVisible
                        ? Icons.visibility_off
                        : Icons.visibility),
                  ),
                ),
                onSubmitted: _saving ? null : (_) => _updatePassword(),
              ),
              const SizedBox(height: 8),
              Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                      onPressed: _saving ? null : _updatePassword,
                      child: const Text('Update password'))),
              if (_message != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(_message!),
                )
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              child: const Text('Done'))
        ],
      );
}

String _initials(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) return words.first.substring(0, 1).toUpperCase();
  return '${words.first.substring(0, 1)}${words.last.substring(0, 1)}'
      .toUpperCase();
}
