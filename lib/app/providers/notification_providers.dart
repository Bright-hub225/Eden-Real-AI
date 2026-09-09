import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_config.dart';
import '../../features/notifications/data/notification_repository.dart';
import '../../features/notifications/domain/notification.dart';
import 'authentication_providers.dart';

final notificationRepositoryProvider = Provider<NotificationRepository?>((ref) {
  if (!AppConfig.hasSupabaseConfig) return null;
  return NotificationRepository(Supabase.instance.client);
});

final notificationsProvider = AsyncNotifierProvider<NotificationsController, List<EdenNotification>>(NotificationsController.new);

final unreadNotificationCountProvider = Provider<int>((ref) => ref.watch(notificationsProvider).valueOrNull?.where((notification) => !notification.isRead).length ?? 0);

class NotificationsController extends AsyncNotifier<List<EdenNotification>> {
  @override
  Future<List<EdenNotification>> build() async {
    ref.watch(authenticationStateProvider);
    return ref.read(notificationRepositoryProvider)?.load() ?? const [];
  }

  Future<void> markRead(String id) async {
    final repository = ref.read(notificationRepositoryProvider);
    if (repository == null) return;
    await repository.markRead(id);
    state = AsyncData([
      for (final notification in state.valueOrNull ?? const <EdenNotification>[])
        EdenNotification(id: notification.id, title: notification.title, message: notification.message, isRead: notification.id == id || notification.isRead, createdAt: notification.createdAt),
    ]);
  }

  Future<void> markAllRead() async {
    final repository = ref.read(notificationRepositoryProvider);
    if (repository == null) return;
    await repository.markAllRead();
    state = AsyncData([
      for (final notification in state.valueOrNull ?? const <EdenNotification>[])
        EdenNotification(id: notification.id, title: notification.title, message: notification.message, isRead: true, createdAt: notification.createdAt),
    ]);
  }
}