import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_theme.dart';
import 'providers/settings_providers.dart';
import 'router.dart';

class EdenApp extends ConsumerWidget {
  const EdenApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(settingsProvider).valueOrNull?.themeMode ?? ThemeMode.system;
    return MaterialApp.router(
      title: 'Eden Bible',
      theme: EdenTheme.light,
      darkTheme: EdenTheme.dark,
      themeMode: themeMode,
      routerConfig: edenRouter,
      debugShowCheckedModeBanner: false,
    );
  }
}
