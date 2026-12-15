import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_config.dart';
import '../../features/notifications/data/notification_repository.dart';
import '../../features/notifications/domain/notification.dart';
import 'authentication_providers.dart';
import 'learning_center_providers.dart';

final notificationRepositoryProvider = Provider<NotificationDataSource?>((ref) {
  if (!AppConfig.hasSupabaseConfig) return null;
  return NotificationRepository(Supabase.instance.client);
});

final notificationsProvider =
    AsyncNotifierProvider<NotificationsController, List<EdenNotification>>(
        NotificationsController.new);

final unreadNotificationCountProvider = Provider<int>((ref) =>
    ref
        .watch(notificationsProvider)
        .valueOrNull
        ?.where((notification) => !notification.isRead)
        .length ??
    0);

final profileUnreadNotificationCountProvider = Provider<int>((ref) =>
    ref.watch(unreadNotificationCountProvider) +
    ref.watch(learningBookNotificationUnreadCountProvider));

class NotificationsController extends AsyncNotifier<List<EdenNotification>> {
  @override
  Future<List<EdenNotification>> build() async {
    final userId = ref.watch(authenticationStateProvider).user?.id;
    final repository = ref.read(notificationRepositoryProvider);
    if (repository == null || userId == null) return const [];

    final notifications = await repository.load();
    try {
      final subscription = repository.watch(userId).listen(
            (updates) => state = AsyncData(updates),
            onError: (Object error, StackTrace stackTrace) =>
                _logRealtimeFailure(error, stackTrace),
            onDone: () => developer.log(
              'Notification updates stopped; the fetched notifications remain available.',
              name: 'eden.notifications',
            ),
          );
      ref.onDispose(() => unawaited(subscription.cancel()));
    } catch (error, stackTrace) {
      _logRealtimeFailure(error, stackTrace);
    }
    return notifications;
  }

  void _logRealtimeFailure(Object error, StackTrace stackTrace) {
    developer.log(
      'Notification updates are unavailable; keeping the fetched notifications (${error.runtimeType}).',
      name: 'eden.notifications',
      stackTrace: stackTrace,
    );
  }

  Future<void> markRead(String id) async {
    final repository = ref.read(notificationRepositoryProvider);
    if (repository == null) return;
    await repository.markRead(id);
    state = AsyncData([
      for (final notification
          in state.valueOrNull ?? const <EdenNotification>[])
        EdenNotification(
          id: notification.id,
          title: notification.title,
          message: notification.message,
          isRead: notification.isRead || notification.id == id,
          createdAt: notification.createdAt,
        ),
    ]);
  }

  Future<void> markAllRead() async {
    final repository = ref.read(notificationRepositoryProvider);
    if (repository == null) return;
    await repository.markAllRead();
    state = AsyncData([
      for (final notification
          in state.valueOrNull ?? const <EdenNotification>[])
        EdenNotification(
          id: notification.id,
          title: notification.title,
          message: notification.message,
          isRead: true,
          createdAt: notification.createdAt,
        ),
    ]);
  }

  Future<int> broadcastNotification({
    required String title,
    required String message,
  }) async {
    final repository = ref.read(notificationRepositoryProvider);
    if (repository == null) {
      throw StateError('Notification service is not configured.');
    }
    return repository.broadcastNotification(title: title, message: message);
  }
}
