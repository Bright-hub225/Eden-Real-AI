import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'eden_launch_splash.dart';
import 'app_theme.dart';
import 'providers/user_data_providers.dart';
import 'providers/settings_providers.dart';
import '../features/reading_plans/data/reading_plan_providers.dart';
import 'router.dart';

class EdenApp extends ConsumerWidget {
  const EdenApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeDashboard = ref.watch(homeDashboardProvider);
    final themeMode =
        ref.watch(settingsProvider).valueOrNull?.themeMode ?? ThemeMode.system;
    ref.watch(readingPlanReminderSyncProvider);
    return MaterialApp.router(
      title: 'Eden Bible',
      theme: EdenTheme.light,
      darkTheme: EdenTheme.dark,
      themeMode: themeMode,
      routerConfig: edenRouter,
      builder: (context, child) => EdenLaunchSplash(
        homeReady: homeDashboard.hasValue || homeDashboard.hasError,
        child: child ?? const SizedBox.shrink(),
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}
