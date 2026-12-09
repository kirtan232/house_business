import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings.dart';

// Settings: dark mode, text size, sounds, and app info. Saved on the phone.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Appearance', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.phone_android), label: Text('System')),
              ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined), label: Text('Light')),
              ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined), label: Text('Dark')),
            ],
            selected: {settings.themeMode},
            onSelectionChanged: (s) => controller.setTheme(s.first),
          ),
          const SizedBox(height: 4),
          Text('System follows your phone\'s light or dark setting.', style: theme.textTheme.bodySmall),
          const Divider(height: 32),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.text_fields),
            title: const Text('Large text'),
            subtitle: const Text('Makes the text in the app bigger.'),
            value: settings.largeText,
            onChanged: controller.setLargeText,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.volume_up_outlined),
            title: const Text('Sounds'),
            subtitle: const Text('A short tap sound when you send a message or save a home. '
                "Uses your phone's volume."),
            value: settings.sounds,
            onChanged: controller.setSounds,
          ),
          const Divider(height: 32),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.info_outline),
            title: Text('HouseBusiness'),
            subtitle: Text('Version 1.0.0'),
          ),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.lock_outline),
            title: Text('Privacy'),
            subtitle: Text('Your email and phone are never shown to other users. Buyers and sellers talk in the app chat.'),
          ),
        ],
      ),
    );
  }
}
