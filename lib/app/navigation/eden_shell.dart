import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app_theme.dart';
import '../providers/notification_providers.dart';

class EdenShell extends ConsumerWidget {
  const EdenShell({required this.child, super.key});

  final Widget child;

  static const destinations = <({String label, IconData icon, String path})>[
    (label: 'Home', icon: Icons.home_rounded, path: '/home'),
    (label: 'Bible', icon: Icons.menu_book_rounded, path: '/bible'),
    (label: 'Eden AI', icon: Icons.auto_awesome_rounded, path: '/eden-ai'),
    (label: 'Settings', icon: Icons.tune_rounded, path: '/settings'),
    (label: 'Profile', icon: Icons.person_rounded, path: '/profile'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadCount = ref.watch(unreadNotificationCountProvider);
    final unreadLabel = unreadCount > 99 ? '99+' : '$unreadCount';
    final location = GoRouterState.of(context).uri.path;
    final selectedIndex = destinations.indexWhere((item) => location.startsWith(item.path));
    final currentIndex = selectedIndex < 0 ? 0 : selectedIndex;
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
                IconButton(
                  tooltip: 'Notifications',
                  onPressed: () => context.push('/notifications'),
                  icon: Badge(
                    isLabelVisible: unreadCount > 0,
                    label: Text(unreadLabel),
                    backgroundColor: palette.primary,
                    textColor: palette.onPrimary,
                    child: Icon(Icons.notifications_none_rounded, color: palette.onSurface),
                  ),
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
                        borderRadius: BorderRadius.circular(EdenRadius.extraLarge),
                        border: Border.all(color: palette.outlineVariant),
                      ),
                      child: NavigationRail(
                        selectedIndex: currentIndex,
                        onDestinationSelected: (value) => context.go(destinations[value].path),
                        backgroundColor: Colors.transparent,
                        elevation: 0,
                        indicatorColor: palette.primaryContainer,
                        indicatorShape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(EdenRadius.large),
                        ),
                        labelType: NavigationRailLabelType.selected,
                        unselectedLabelTextStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: palette.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                        selectedLabelTextStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: palette.primary,
                          fontWeight: FontWeight.w700,
                        ),
                        selectedIconTheme: IconThemeData(color: palette.primary),
                        unselectedIconTheme: IconThemeData(color: palette.onSurfaceVariant),
                        destinations: destinations
                            .map(
                              (destination) => NavigationRailDestination(
                                icon: Icon(destination.icon),
                                selectedIcon: Icon(destination.icon),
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
              IconButton(
                tooltip: 'Notifications',
                onPressed: () => context.push('/notifications'),
                icon: Badge(
                  isLabelVisible: unreadCount > 0,
                  label: Text(unreadLabel),
                  backgroundColor: palette.primary,
                  textColor: palette.onPrimary,
                  child: Icon(Icons.notifications_none_rounded, color: palette.onSurface),
                ),
              ),
              const SizedBox(width: 8),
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
                  border: Border.all(color: palette.outlineVariant.withValues(alpha: 0.8)),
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
                  onDestinationSelected: (value) => context.go(destinations[value].path),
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
                          icon: Icon(destination.icon),
                          selectedIcon: Icon(destination.icon),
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
}
