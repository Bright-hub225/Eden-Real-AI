import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Eden Bible', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push('/notifications'),
            icon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text(unreadLabel),
              child: const Icon(Icons.notifications_none_rounded),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: child,
      bottomNavigationBar: SafeArea(
        child: Container(
          height: 76,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
          ),
          child: Row(
            children: [
              _DestinationButton(destination: destinations[0], selected: currentIndex == 0, onTap: () => context.go(destinations[0].path)),
              _DestinationButton(destination: destinations[1], selected: currentIndex == 1, onTap: () => context.go(destinations[1].path)),
              Expanded(
                child: Center(
                  child: FloatingActionButton(
                    heroTag: 'eden-ai-navigation',
                    tooltip: destinations[2].label,
                    onPressed: () => context.go(destinations[2].path),
                    child: Icon(destinations[2].icon),
                  ),
                ),
              ),
              _DestinationButton(destination: destinations[3], selected: currentIndex == 3, onTap: () => context.go(destinations[3].path)),
              _DestinationButton(destination: destinations[4], selected: currentIndex == 4, onTap: () => context.go(destinations[4].path)),
            ],
          ),
        ),
      ),
    );
  }
}

class _DestinationButton extends StatelessWidget {
  const _DestinationButton({required this.destination, required this.selected, required this.onTap});

  final ({String label, IconData icon, String path}) destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurfaceVariant;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(destination.icon, color: color),
          const SizedBox(height: 2),
          Text(destination.label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color, fontWeight: selected ? FontWeight.w700 : null)),
        ]),
      ),
    );
  }
}
