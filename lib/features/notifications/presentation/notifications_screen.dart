import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/notification_providers.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadNotificationCountProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications'), actions: [TextButton(onPressed: unread == 0 ? null : () => ref.read(notificationsProvider.notifier).markAllRead(), child: const Text('Read all'))]),
      body: notifications.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(child: FilledButton(onPressed: () => ref.invalidate(notificationsProvider), child: const Text('Retry'))),
        data: (items) => items.isEmpty
            ? const Center(child: Text('No notifications'))
            : ListView(padding: const EdgeInsets.all(20), children: [
                for (final notification in items)
                  ListTile(
                    leading: Icon(notification.isRead ? Icons.notifications_none_rounded : Icons.notifications_active_rounded),
                    title: Text(notification.title, style: TextStyle(fontWeight: notification.isRead ? FontWeight.normal : FontWeight.w700)),
                    subtitle: Text('${notification.message}\n${notification.createdAt}'),
                    isThreeLine: true,
                    onTap: notification.isRead ? null : () => ref.read(notificationsProvider.notifier).markRead(notification.id),
                  ),
              ]),
      ),
    );
  }
}
