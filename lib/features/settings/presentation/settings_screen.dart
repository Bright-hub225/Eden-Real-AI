import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_config.dart';
import '../../../app/providers/settings_providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return settings.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => Center(child: FilledButton(onPressed: () => ref.invalidate(settingsProvider), child: const Text('Retry'))),
      data: (state) => ListView(padding: const EdgeInsets.all(20), children: [
      Text('Settings', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 20),
      if (state.errorMessage != null) ...[
        Text(state.errorMessage!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        const SizedBox(height: 8),
      ],
      const _SectionTitle(title: 'Appearance'),
      RadioGroup<ThemeMode>(
        groupValue: state.themeMode,
        onChanged: (value) {
          if (value != null) ref.read(settingsProvider.notifier).setThemeMode(value);
        },
        child: const Column(children: [
          RadioListTile<ThemeMode>(value: ThemeMode.system, title: Text('System theme')),
          RadioListTile<ThemeMode>(value: ThemeMode.light, title: Text('Light theme')),
          RadioListTile<ThemeMode>(value: ThemeMode.dark, title: Text('Dark theme')),
        ]),
      ),
      const _SectionTitle(title: 'Bible reading'),
      SwitchListTile(title: const Text('Show verse numbers'), value: state.showVerseNumbers, onChanged: (value) => ref.read(settingsProvider.notifier).setShowVerseNumbers(value)),
      SwitchListTile(title: const Text('Remember last position'), value: state.rememberLastPosition, onChanged: (value) => ref.read(settingsProvider.notifier).setRememberLastPosition(value)),
      const _SectionTitle(title: 'Notifications'),
      const SwitchListTile(
        title: Text('Daily Scripture reminders'),
        subtitle: Text('Unavailable until notification permissions and scheduling are supported.'),
        value: false,
        onChanged: null,
      ),
      const _SectionTitle(title: 'Data'),
      ListTile(
        key: const ValueKey('settingsResetTile'),
        leading: const Icon(Icons.restore_outlined),
        title: const Text('Reset settings'),
        subtitle: const Text('Restore the four Eden settings to their defaults.'),
        onTap: () => _confirmReset(context, ref),
      ),
      const _SectionTitle(title: 'Synchronization'),
      const ListTile(leading: Icon(Icons.cloud_off_outlined), title: Text('Local-only settings'), subtitle: Text('Cloud synchronization is unavailable until local account isolation is implemented.')),
      const _SectionTitle(title: 'About'),
      ListTile(leading: const Icon(Icons.info_outline_rounded), title: const Text('Eden Bible'), subtitle: Text('Version ${AppConfig.appVersion}')),
    ]),
    );
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset settings?'),
        content: const Text('Only the four Settings preferences will be reset. Your Bible data and study content will remain unchanged.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Reset')),
        ],
      ),
    );
    if (confirmed == true) await ref.read(settingsProvider.notifier).resetAllSettings();
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 4), child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)));
}
