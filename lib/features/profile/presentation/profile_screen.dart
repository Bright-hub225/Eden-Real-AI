import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authenticationStateProvider);
    if (authState.status != AuthenticationStatus.authenticated || authState.user == null) {
      return _SignedOutProfile(onSignIn: () => context.push('/auth/login'));
    }

    final profile = ref.watch(profileProvider);
    final unreadNotifications = ref.watch(unreadNotificationCountProvider);
    final studySummary = ref.watch(profileStudySummaryProvider);
    return profile.when(
      loading: () => const _ProfileLoading(),
      error: (_, __) => _ProfileError(onRetry: () => ref.invalidate(profileProvider)),
      data: (value) => value == null
          ? _MissingProfile(onRetry: () => ref.invalidate(profileProvider))
          : _SignedInProfile(
              profile: value,
              email: authState.user!.email,
              unreadNotifications: unreadNotifications,
              studySummary: studySummary,
              onAvatarChanged: () => _pickAvatar(value),
              onRemoveAvatar: value.avatarUrl == null ? null : () => _removeAvatar(),
              onSecurity: () => _showSecurity(context, authState.user!.email),
              onEditName: () => _editDisplayName(context, value.displayName),
              onSignOut: () => _signOut(context),
            ),
    );
  }

  Future<void> _editDisplayName(BuildContext context, String? currentName) async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _EditDisplayNameDialog(
        currentName: currentName,
        onSave: (name) => ref.read(profileProvider.notifier).updateDisplayName(name),
      ),
    );
    if (updated == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your Eden profile was updated.')));
    }
  }

  Future<void> _signOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out of Eden?'),
        content: const Text('Your local study remains on this device. You can sign back in any time.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(authenticationStateProvider.notifier).signOut();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to sign out. Please try again.')));
      }
    }
  }

  Future<void> _pickAvatar(Profile profile) async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 1024, maxHeight: 1024);
    if (image == null || !mounted) return;
    try {
      await ref.read(profileProvider.notifier).uploadAvatar(fileName: image.name, bytes: await image.readAsBytes());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile photo updated.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile photo could not be updated.')));
    }
  }

  Future<void> _removeAvatar() async {
    try {
      await ref.read(profileProvider.notifier).removeAvatar();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile photo removed.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile photo could not be removed.')));
    }
  }

  Future<void> _showSecurity(BuildContext context, String currentEmail) async {
    await showDialog<void>(context: context, builder: (_) => _AccountSecurityDialog(currentEmail: currentEmail, onEmailUpdate: (email) => ref.read(authenticationStateProvider.notifier).updateEmail(email), onPasswordUpdate: (password) => ref.read(authenticationStateProvider.notifier).updatePassword(password)));
  }
}

class _ProfileLoading extends StatelessWidget {
  const _ProfileLoading();

  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator());
}

class _ProfileError extends StatelessWidget {
  const _ProfileError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _StateMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Your profile is unavailable',
        message: 'Check your connection and try again. Your account has not been changed.',
        actionLabel: 'Try again',
        onAction: onRetry,
      );
}

class _MissingProfile extends StatelessWidget {
  const _MissingProfile({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _StateMessage(
        icon: Icons.person_search_outlined,
        title: 'We could not load your Eden profile',
        message: 'Your sign-in is active, but your profile is not available yet.',
        actionLabel: 'Try again',
        onAction: onRetry,
      );
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({required this.icon, required this.title, required this.message, required this.actionLabel, required this.onAction});

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 44, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 20),
              FilledButton.icon(onPressed: onAction, icon: const Icon(Icons.refresh_rounded), label: Text(actionLabel)),
            ],
          ),
        ),
      );
}

class _SignedOutProfile extends StatelessWidget {
  const _SignedOutProfile({required this.onSignIn});

  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) => _CenteredContent(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _AvatarFallback(initials: '?', size: 76),
            const SizedBox(height: 20),
            Text('Your Eden profile', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text('Sign in to keep your personal study connected across Eden.', textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton.icon(onPressed: onSignIn, icon: const Icon(Icons.login_rounded), label: const Text('Sign in')),
          ],
        ),
      );
}

class _SignedInProfile extends StatelessWidget {
  const _SignedInProfile({required this.profile, required this.email, required this.unreadNotifications, required this.studySummary, required this.onEditName, required this.onSignOut, required this.onAvatarChanged, required this.onRemoveAvatar, required this.onSecurity});

  final Profile profile;
  final String email;
  final int unreadNotifications;
  final AsyncValue<UserStudySummary> studySummary;
  final VoidCallback onEditName;
  final Future<void> Function() onSignOut;
  final VoidCallback onAvatarChanged;
  final VoidCallback? onRemoveAvatar;
  final VoidCallback onSecurity;

  @override
  Widget build(BuildContext context) {
    final name = profile.displayName?.trim();
    final displayName = name?.isNotEmpty == true ? name! : 'Your Eden profile';
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        _CenteredContent(
          child: Column(
            children: [
              _ProfileAvatar(url: profile.avatarUrl, initials: _initials(displayName), onTap: onAvatarChanged, onRemove: onRemoveAvatar),
              const SizedBox(height: 16),
              Text(displayName, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(email, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _StatusChip(label: profile.accountStatusLabel, icon: Icons.verified_user_outlined),
                  _StatusChip(label: profile.roleLabel, icon: profile.isAdministrator ? Icons.admin_panel_settings_outlined : Icons.person_outline_rounded),
                ],
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(onPressed: onEditName, icon: const Icon(Icons.edit_outlined), label: const Text('Edit profile')),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _ProfileSection(
          title: 'Account',
          children: [
            _InfoTile(icon: Icons.badge_outlined, title: 'Display name', subtitle: name?.isNotEmpty == true ? name! : 'Not set', onTap: onEditName),
            _InfoTile(icon: Icons.alternate_email_rounded, title: 'Email address', subtitle: email),
            _InfoTile(icon: Icons.lock_outline_rounded, title: 'Account security', subtitle: 'Change email or password', onTap: onSecurity),
            _InfoTile(icon: Icons.shield_outlined, title: 'Account status', subtitle: profile.accountStatusLabel),
          ],
        ),
        const SizedBox(height: 16),
        _ProfileStudyOverview(summary: studySummary),
        const SizedBox(height: 16),
        _ProfileSection(
          title: 'Your Eden',
          children: [
            _ActionTile(
              key: const ValueKey('profileBibleStudyTile'),
              icon: Icons.menu_book_outlined,
              title: 'Bible study',
              subtitle: 'Return to your Scripture workspace',
              onTap: () => context.go('/bible'),
            ),
            _ActionTile(
              key: const ValueKey('profileEdenAiTile'),
              icon: Icons.auto_awesome_outlined,
              title: 'Eden AI',
              subtitle: 'Explore Scripture with the Eden assistant',
              onTap: () => context.go('/eden-ai'),
            ),
            _ActionTile(
              key: const ValueKey('profileNotificationsTile'),
              icon: Icons.notifications_none_rounded,
              title: 'Notifications',
              subtitle: unreadNotifications == 0 ? 'You are all caught up' : '$unreadNotifications unread notification${unreadNotifications == 1 ? '' : 's'}',
              onTap: () => context.push('/notifications'),
              trailing: unreadNotifications > 0 ? Badge(label: Text(unreadNotifications > 99 ? '99+' : '$unreadNotifications')) : null,
            ),
          ],
        ),
        const SizedBox(height: 16),
        _ProfileSection(
          title: 'Preferences',
          children: [
            _ActionTile(
              key: const ValueKey('profileSettingsTile'),
              icon: Icons.tune_rounded,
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
            _InfoTile(icon: Icons.info_outline_rounded, title: 'Eden Bible', subtitle: 'Version ${AppConfig.appVersion}'),
            _InfoTile(icon: Icons.lock_outline_rounded, title: 'Privacy and security', subtitle: 'Your account is protected by Supabase Auth and row-level security'),
          ],
        ),
        const SizedBox(height: 24),
        _SignOutButton(onSignOut: onSignOut),
      ],
    );
  }
}

class _ProfileStudyOverview extends StatelessWidget {
  const _ProfileStudyOverview({required this.summary});

  final AsyncValue<UserStudySummary> summary;

  @override
  Widget build(BuildContext context) {
    return _ProfileSection(
      title: 'Study overview',
      children: [
        summary.when(
          loading: () => const ListTile(leading: CircularProgressIndicator(), title: Text('Loading study summary...')),
          error: (_, __) => const ListTile(leading: Icon(Icons.cloud_off_outlined), title: Text('Study summary unavailable'), subtitle: Text('Your saved study data remains available in the study workspace.')),
          data: (value) => Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 24,
              runSpacing: 16,
              children: [
                _StudyCount(label: 'Bookmarks', value: value.bookmarkCount),
                _StudyCount(label: 'Highlights', value: value.highlightCount),
                _StudyCount(label: 'Notes', value: value.noteCount),
                if (value.progress != null) _StudyCount(label: 'Last read', value: value.progress!.chapter, suffix: value.progress!.book),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StudyCount extends StatelessWidget {
  const _StudyCount({required this.label, required this.value, this.suffix});

  final String label;
  final int value;
  final String? suffix;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('$value${suffix == null ? '' : ' $suffix'}', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)), Text(label)]);
}

class _CenteredContent extends StatelessWidget {
  const _CenteredContent({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: child),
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
              child: Text(title, style: Theme.of(context).textTheme.labelLarge?.copyWith(letterSpacing: 0.8, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.primary)),
            ),
            Card(
              child: Column(children: [for (var index = 0; index < children.length; index++) ...[if (index > 0) const Divider(height: 1, indent: 64), children[index]]]),
            ),
          ],
        ),
      );
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.title, required this.subtitle, this.onTap});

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
        trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
      );
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap, this.trailing});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ListTile(
        key: key,
        leading: Icon(icon),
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
  Widget build(BuildContext context) => Chip(avatar: Icon(icon, size: 17), label: Text(label));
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
          icon: _isSigningOut ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.logout_rounded),
          label: Text(_isSigningOut ? 'Signing out...' : 'Sign out'),
        ),
      );
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.url, required this.initials, required this.onTap, this.onRemove});

  final String? url;
  final String initials;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(url ?? '');
    final hasSafeUrl = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    final avatar = !hasSafeUrl
        ? _AvatarFallback(initials: initials, size: 96)
        : ClipOval(
            child: SizedBox.square(
              dimension: 96,
              child: Image.network(
                uri.toString(),
                fit: BoxFit.cover,
                semanticLabel: 'Profile photo',
                loadingBuilder: (context, child, progress) => progress == null ? child : _AvatarFallback(initials: initials, size: 96),
                errorBuilder: (context, error, stackTrace) => _AvatarFallback(initials: initials, size: 96),
              ),
            ),
          );
    return Stack(
      children: [
        Semantics(button: true, label: 'Change profile photo', child: InkWell(onTap: onTap, customBorder: const CircleBorder(), child: avatar)),
        if (onRemove != null)
          Positioned(
            right: 0,
            bottom: 0,
            child: PopupMenuButton<String>(
              tooltip: 'Profile photo actions',
              onSelected: (value) {
                if (value == 'remove') onRemove!();
              },
              itemBuilder: (context) => const [PopupMenuItem(value: 'remove', child: Text('Remove photo'))],
              child: DecoratedBox(
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, shape: BoxShape.circle),
                child: const Padding(padding: EdgeInsets.all(7), child: Icon(Icons.more_horiz, size: 18, color: Colors.white)),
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
        child: Text(initials, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onPrimaryContainer)),
      );
}

class _EditDisplayNameDialog extends StatefulWidget {
  const _EditDisplayNameDialog({required this.currentName, required this.onSave});

  final String? currentName;
  final Future<void> Function(String name) onSave;

  @override
  State<_EditDisplayNameDialog> createState() => _EditDisplayNameDialogState();
}

class _EditDisplayNameDialogState extends State<_EditDisplayNameDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.currentName ?? '');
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
            decoration: InputDecoration(labelText: 'Display name', errorText: _error),
            validator: (value) => Profile.normalizeDisplayName(value) == null ? 'Enter a name between 1 and 80 characters.' : null,
            onFieldSubmitted: _isSaving ? null : (_) => _save(),
          ),
        ),
        actions: [
          TextButton(onPressed: _isSaving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: _isSaving ? null : _save,
            icon: _isSaving ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check_rounded),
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
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = 'Unable to save your profile. Please try again.';
        });
      }
    }
  }
}

class _AccountSecurityDialog extends StatefulWidget {
  const _AccountSecurityDialog({required this.currentEmail, required this.onEmailUpdate, required this.onPasswordUpdate});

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

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _updateEmail() async {
    final email = _emailController.text.trim();
    if (!email.contains('@')) {
      setState(() => _message = 'Enter a valid email address.');
      return;
    }
    await _run(() => widget.onEmailUpdate(email), 'Confirmation may be required for the new email address.');
  }

  Future<void> _updatePassword() async {
    final password = _passwordController.text;
    if (password.length < 8) {
      setState(() => _message = 'Password must be at least 8 characters.');
      return;
    }
    await _run(() => widget.onPasswordUpdate(password), 'Password updated successfully.');
  }

  Future<void> _run(Future<void> Function() action, String successMessage) async {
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
              Text('Current email: ${widget.currentEmail}'),
              const SizedBox(height: 16),
              TextField(controller: _emailController, enabled: !_saving, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'New email address')),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _saving ? null : _updateEmail, child: const Text('Update email'))),
              const Divider(),
              TextField(controller: _passwordController, enabled: !_saving, obscureText: true, decoration: const InputDecoration(labelText: 'New password')),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _saving ? null : _updatePassword, child: const Text('Update password'))),
              if (_message != null) ...[const SizedBox(height: 12), Text(_message!)],
            ],
          ),
        ),
        actions: [TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Done'))],
      );
}

String _initials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((word) => word.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) return words.first.substring(0, 1).toUpperCase();
  return '${words.first.substring(0, 1)}${words.last.substring(0, 1)}'.toUpperCase();
}
