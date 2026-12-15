import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app_theme.dart';
import '../providers/notification_providers.dart';
import '../providers/settings_providers.dart';
import '../../core/widgets/eden_brand_icon.dart';

class EdenShell extends ConsumerWidget {
  const EdenShell({required this.child, super.key});

  final Widget child;

  static const destinations = <({String label, Widget icon, String path})>[
    (label: 'Home', icon: Icon(Icons.home_rounded), path: '/home'),
    (label: 'Bible', icon: Icon(Icons.menu_book_rounded), path: '/bible'),
    (label: 'Eden AI', icon: EdenBrandIcon(), path: '/eden-ai'),
    (label: 'Settings', icon: Icon(Icons.tune_rounded), path: '/settings'),
    (label: 'Profile', icon: Icon(Icons.person_rounded), path: '/profile'),
  ];
  static const _settingsOpenedFromEdenAi = 'settings-opened-from-eden-ai';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadCount = ref.watch(unreadNotificationCountProvider);
    final unreadLabel = unreadCount > 99 ? '99+' : '$unreadCount';
    final routeState = GoRouterState.of(context);
    final location = routeState.uri.path;
    final selectedIndex =
        destinations.indexWhere((item) => location.startsWith(item.path));
    final currentIndex = selectedIndex < 0 ? 0 : selectedIndex;
    final showBibleActions = location == '/bible';
    final palette = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 900;

        if (useRail) {
          return Scaffold(
            appBar: AppBar(
              title: Text(
                'Eden Bible',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              actions: [
                _ShellAppBarActions(
                  showBibleActions: showBibleActions,
                  unreadCount: unreadCount,
                  unreadLabel: unreadLabel,
                ),
              ],
              backgroundColor: palette.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
            ),
            body: Row(
              children: [
                SafeArea(
                  top: false,
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius:
                            BorderRadius.circular(EdenRadius.extraLarge),
                        border: Border.all(color: palette.outlineVariant),
                      ),
                      child: NavigationRail(
                        selectedIndex: currentIndex,
                        onDestinationSelected: (value) => _selectDestination(
                          context,
                          value,
                          location,
                          routeState.extra,
                        ),
                        backgroundColor: Colors.transparent,
                        indicatorColor: palette.primaryContainer,
                        indicatorShape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(EdenRadius.large),
                        ),
                        labelType: NavigationRailLabelType.selected,
                        unselectedLabelTextStyle:
                            Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: palette.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                        selectedLabelTextStyle:
                            Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: palette.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                        selectedIconTheme:
                            IconThemeData(color: palette.primary),
                        unselectedIconTheme:
                            IconThemeData(color: palette.onSurfaceVariant),
                        destinations: destinations
                            .map(
                              (destination) => NavigationRailDestination(
                                icon: destination.icon,
                                selectedIcon: destination.icon,
                                label: Text(destination.label),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                ),
                Expanded(child: child),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(
              'Eden Bible',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            actions: [
              _ShellAppBarActions(
                showBibleActions: showBibleActions,
                unreadCount: unreadCount,
                unreadLabel: unreadLabel,
              ),
            ],
            backgroundColor: palette.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
          ),
          body: child,
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(EdenRadius.extraLarge),
                  border: Border.all(
                      color: palette.outlineVariant.withValues(alpha: 0.8)),
                  boxShadow: [
                    BoxShadow(
                      color: palette.shadow.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: NavigationBar(
                  height: 78,
                  selectedIndex: currentIndex,
                  onDestinationSelected: (value) => _selectDestination(
                    context,
                    value,
                    location,
                    routeState.extra,
                  ),
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  indicatorColor: palette.primaryContainer,
                  indicatorShape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(EdenRadius.large),
                  ),
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  destinations: destinations
                      .map(
                        (destination) => NavigationDestination(
                          icon: destination.icon,
                          selectedIcon: destination.icon,
                          label: destination.label,
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _selectDestination(
    BuildContext context,
    int index,
    String location,
    Object? extra,
  ) {
    final destination = destinations[index].path;
    if (destination == '/settings' && location == '/eden-ai') {
      context.push('/settings', extra: _settingsOpenedFromEdenAi);
      return;
    }
    if (destination == '/eden-ai' &&
        location == '/settings' &&
        extra == _settingsOpenedFromEdenAi) {
      context.pop();
      return;
    }
    context.go(destination);
  }
}

class _ShellAppBarActions extends ConsumerWidget {
  const _ShellAppBarActions({
    required this.showBibleActions,
    required this.unreadCount,
    required this.unreadLabel,
  });

  final bool showBibleActions;
  final int unreadCount;
  final String unreadLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).colorScheme;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showBibleActions)
          IconButton(
            tooltip: 'Search Scripture',
            onPressed: () => context.push('/bible/search'),
            icon: const Icon(Icons.search_rounded),
          ),
        if (showBibleActions)
          IconButton(
            tooltip:
                isDarkMode ? 'Switch to light mode' : 'Switch to dark mode',
            onPressed: () => ref
                .read(settingsProvider.notifier)
                .setThemeMode(isDarkMode ? ThemeMode.light : ThemeMode.dark),
            icon: Icon(
              isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            ),
          ),
        IconButton(
          tooltip: 'Notifications',
          onPressed: () => context.push('/notifications'),
          icon: Badge(
            isLabelVisible: unreadCount > 0,
            label: Text(unreadLabel),
            backgroundColor: palette.primary,
            textColor: palette.onPrimary,
            child: Icon(
              Icons.notifications_none_rounded,
              color: palette.onSurface,
            ),
          ),
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}
