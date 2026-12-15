import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_config.dart';
import '../../../app/providers/settings_providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return settings.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Settings could not be loaded.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => ref.invalidate(settingsProvider),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      data: (state) => ListView(padding: const EdgeInsets.all(20), children: [
        Text('Settings',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 20),
        if (state.errorMessage != null) ...[
          Text(state.errorMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
          const SizedBox(height: 8),
        ],
        const _SectionTitle(title: 'Appearance'),
        RadioGroup<ThemeMode>(
          groupValue: state.themeMode,
          onChanged: (value) {
            if (value != null) {
              ref.read(settingsProvider.notifier).setThemeMode(value);
            }
          },
          child: const Column(children: [
            RadioListTile<ThemeMode>(
                value: ThemeMode.system, title: Text('System theme')),
            RadioListTile<ThemeMode>(
                value: ThemeMode.light, title: Text('Light theme')),
            RadioListTile<ThemeMode>(
                value: ThemeMode.dark, title: Text('Dark theme')),
          ]),
        ),
        const _SectionTitle(title: 'Bible reading'),
        SwitchListTile(
            title: const Text('Show verse numbers'),
            value: state.showVerseNumbers,
            onChanged: (value) =>
                ref.read(settingsProvider.notifier).setShowVerseNumbers(value)),
        SwitchListTile(
            title: const Text('Remember last position'),
            value: state.rememberLastPosition,
            onChanged: (value) => ref
                .read(settingsProvider.notifier)
                .setRememberLastPosition(value)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Bible text size (${state.readerFontSize.round()} pt)'),
              Slider(
                key: const ValueKey('readerFontSizeSlider'),
                value: state.readerFontSize,
                min: SettingsState.minimumReaderFontSize,
                max: SettingsState.maximumReaderFontSize,
                divisions: (SettingsState.maximumReaderFontSize -
                        SettingsState.minimumReaderFontSize)
                    .round(),
                label: '${state.readerFontSize.round()} pt',
                onChanged: (value) => ref
                    .read(settingsProvider.notifier)
                    .setReaderFontSize(value),
              ),
              const SizedBox(height: 8),
              _SettingsDropdown<ReaderLineSpacing>(
                key: const ValueKey('readerLineSpacingDropdown'),
                label: 'Line spacing',
                value: state.readerLineSpacing,
                values: ReaderLineSpacing.values,
                labelFor: (value) => value.label,
                onChanged: (value) {
                  if (value != null) {
                    ref
                        .read(settingsProvider.notifier)
                        .setReaderLineSpacing(value);
                  }
                },
              ),
              const SizedBox(height: 12),
              _SettingsDropdown<ScriptureFontStyle>(
                key: const ValueKey('scriptureFontStyleDropdown'),
                label: 'Scripture font style',
                value: state.scriptureFontStyle,
                values: ScriptureFontStyle.values,
                labelFor: (value) => value.label,
                onChanged: (value) {
                  if (value != null) {
                    ref
                        .read(settingsProvider.notifier)
                        .setScriptureFontStyle(value);
                  }
                },
              ),
              const SizedBox(height: 12),
              _SettingsDropdown<ReaderBackground>(
                key: const ValueKey('readerBackgroundDropdown'),
                label: 'Reader background',
                value: state.readerBackground,
                values: ReaderBackground.values,
                labelFor: (value) => value.label,
                onChanged: (value) {
                  if (value != null) {
                    ref
                        .read(settingsProvider.notifier)
                        .setReaderBackground(value);
                  }
                },
              ),
            ],
          ),
        ),
        const _SectionTitle(title: 'Notifications'),
        const SwitchListTile(
          title: Text('Daily Scripture reminders'),
          subtitle: Text(
              'Unavailable until notification permissions and scheduling are supported.'),
          value: false,
          onChanged: null,
        ),
        SwitchListTile(
          key: const ValueKey('learningCenterNewBookNotifications'),
          title: const Text('New-book notifications'),
          subtitle: const Text(
            'Show new Learning Center books in Eden Notifications and your Profile. In-app only.',
          ),
          value: state.learningCenterNewBookNotifications,
          onChanged: (value) => ref
              .read(settingsProvider.notifier)
              .setLearningCenterNewBookNotifications(value),
        ),
        const _SectionTitle(title: 'Data'),
        ListTile(
          key: const ValueKey('settingsResetTile'),
          leading: const Icon(Icons.restore_outlined),
          title: const Text('Reset settings'),
          subtitle: const Text('Restore all Eden settings to their defaults.'),
          onTap: () => _confirmReset(context, ref),
        ),
        const _SectionTitle(title: 'Contact'),
        ListTile(
          key: const ValueKey('settingsContactTile'),
          leading: const Icon(Icons.contact_support_outlined),
          title: const Text('Contact us'),
          subtitle: const Text(
              'Call, email, or message Awakening Christian Gathering.'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => context.push('/contact'),
        ),
        const _SectionTitle(title: 'About'),
        ListTile(
            leading: const Icon(Icons.info_outline_rounded),
            title: const Text('Eden Bible'),
            subtitle: Text('Version ${AppConfig.appVersion}')),
      ]),
    );
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset settings?'),
        content: const Text(
            'Only Settings preferences will be reset. Your Bible data and study content will remain unchanged.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Reset')),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(settingsProvider.notifier).resetAllSettings();
    }
  }
}

class _SettingsDropdown<T> extends StatelessWidget {
  const _SettingsDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.values,
    required this.labelFor,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> values;
  final String Function(T) labelFor;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final option in values)
            DropdownMenuItem<T>(
              value: option,
              child: Text(labelFor(option)),
            ),
        ],
        onChanged: onChanged,
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 4),
      child: Text(title,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w700)));
}
