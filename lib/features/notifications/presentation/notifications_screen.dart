import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers/notification_providers.dart';
import '../../../app/providers/profile_providers.dart';
import '../../../app/providers/learning_center_providers.dart';
import '../../../app/providers/settings_providers.dart';
import '../domain/notification.dart';
import '../../learning_center/domain/learning_book_notification.dart';
import '../../learning_center/data/learning_catalog_api_client.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final learningNotifications = ref.watch(learningBookNotificationsProvider);
    final learningNotificationsEnabled = ref
            .watch(settingsProvider)
            .valueOrNull
            ?.learningCenterNewBookNotifications ??
        true;
    final unread = ref.watch(profileUnreadNotificationCountProvider);
    final isAdmin =
        ref.watch(profileProvider).valueOrNull?.isAdministrator ?? false;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (isAdmin)
            IconButton(
              key: const ValueKey('sendBroadcastNotification'),
              tooltip: 'Send notification to all users',
              onPressed: () => _composeBroadcast(context, ref),
              icon: const Icon(Icons.campaign_outlined),
            ),
          IconButton(
            tooltip: 'Refresh notifications',
            onPressed: () => _refresh(context, ref),
            icon: const Icon(Icons.refresh_rounded),
          ),
          TextButton(
            onPressed: unread == 0 ? null : () => _markAllRead(context, ref),
            child: const Text('Read all'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _refresh(context, ref),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            const _SectionHeading(title: 'Learning Center'),
            if (!learningNotificationsEnabled)
              _NotificationsMessage(
                message:
                    'New-book notifications are off. You can turn them on in Settings.',
                actionLabel: 'Open settings',
                onAction: () => context.push('/settings'),
              )
            else
              learningNotifications.when(
                loading: () => const _NotificationsLoading(
                  label: 'Loading Learning Center notifications',
                ),
                error: (error, _) => _NotificationsMessage(
                  message: 'Learning Center notifications could not be loaded.',
                  actionLabel: 'Retry',
                  onAction: () =>
                      ref.invalidate(learningBookNotificationsProvider),
                ),
                data: (items) => items.isEmpty
                    ? const _NotificationsMessage(
                        message:
                            'New-book alerts will appear here when newly published books are found.',
                      )
                    : Column(
                        children: [
                          for (final notification in items)
                            _LearningBookNotificationTile(
                              notification: notification,
                              onTap: () => _openLearningBookNotification(
                                context,
                                ref,
                                notification.book.id,
                              ),
                            ),
                        ],
                      ),
              ),
            const SizedBox(height: 24),
            const _SectionHeading(title: 'Eden notifications'),
            notifications.when(
              loading: () => const _NotificationsLoading(
                label: 'Loading Eden notifications',
              ),
              error: (error, _) => _NotificationsMessage(
                message: 'Notifications could not be loaded.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(notificationsProvider),
              ),
              data: (items) => items.isEmpty
                  ? const _NotificationsMessage(
                      message: 'No Eden account notifications.',
                    )
                  : Column(
                      children: [
                        for (final notification in items)
                          _NotificationTile(
                            notification: notification,
                            onTap: notification.isRead
                                ? null
                                : () => _markRead(
                                      context,
                                      ref,
                                      notification.id,
                                    ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    try {
      final catalogue = await ref.refresh(
        learningCatalogueProvider(
          ref.read(learningCatalogHomeQueryProvider),
        ).future,
      );
      final refreshError = catalogue.refreshError;
      if (refreshError != null) {
        developer.log(
          'Learning Center catalog refresh failed; using cached books.',
          name: 'eden.notifications',
          error: refreshError,
        );
        if (context.mounted) {
          _showMessage(
            context,
            'Learning Center could not be refreshed. Showing saved notifications.',
          );
        }
      }
    } on LearningCatalogException catch (error, stackTrace) {
      developer.log(
        'Could not refresh Learning Center books from notifications.',
        name: 'eden.notifications',
        error: error,
        stackTrace: stackTrace,
      );
      if (context.mounted) {
        _showMessage(
          context,
          'Learning Center could not be refreshed. Showing saved notifications.',
        );
      }
    }
    ref.invalidate(notificationsProvider);
    ref.invalidate(learningBookNotificationsProvider);
    await Future.wait([
      ref.read(notificationsProvider.future),
      ref.read(learningBookNotificationsProvider.future),
    ]);
  }

  Future<void> _composeBroadcast(BuildContext context, WidgetRef ref) async {
    try {
      final content = await showDialog<(String, String)>(
        context: context,
        builder: (_) => const _BroadcastNotificationDialog(),
      );
      if (content == null) return;
      if (!context.mounted) return;
      final recipients =
          await ref.read(notificationsProvider.notifier).broadcastNotification(
                title: content.$1,
                message: content.$2,
              );
      if (context.mounted) {
        _showMessage(
          context,
          'Notification sent to $recipients ${recipients == 1 ? 'user' : 'users'}.',
        );
      }
    } catch (error, stackTrace) {
      developer.log(
        'Could not broadcast an in-app notification (${error.runtimeType}).',
        name: 'eden.notifications',
        stackTrace: stackTrace,
      );
      if (context.mounted) {
        _showMessage(
          context,
          'The notification could not be sent. Please retry.',
        );
      }
    }
  }

  Future<void> _markRead(
    BuildContext context,
    WidgetRef ref,
    String id,
  ) async {
    try {
      await ref.read(notificationsProvider.notifier).markRead(id);
    } catch (error, stackTrace) {
      if (!context.mounted) return;
      _reportReadFailure(context, error, stackTrace);
    }
  }

  Future<void> _markAllRead(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(notificationsProvider.notifier).markAllRead();
      await ref.read(learningBookNotificationsProvider.notifier).markAllRead();
    } catch (error, stackTrace) {
      if (!context.mounted) return;
      _reportReadFailure(context, error, stackTrace);
    }
  }

  Future<void> _openLearningBookNotification(
    BuildContext context,
    WidgetRef ref,
    int bookId,
  ) async {
    try {
      await ref
          .read(learningBookNotificationsProvider.notifier)
          .markRead(bookId);
      if (context.mounted) {
        context.push('/learning-center/books/$bookId');
      }
    } catch (error, stackTrace) {
      if (!context.mounted) return;
      _reportReadFailure(context, error, stackTrace);
    }
  }

  void _reportReadFailure(
    BuildContext context,
    Object error,
    StackTrace stackTrace,
  ) {
    developer.log(
      'Could not update notification read status (${error.runtimeType}).',
      name: 'eden.notifications',
      stackTrace: stackTrace,
    );
    if (context.mounted) {
      _showMessage(context, 'Notification status could not be updated.');
    }
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          title,
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
      );
}

class _NotificationsLoading extends StatelessWidget {
  const _NotificationsLoading({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: CircularProgressIndicator(semanticsLabel: label),
        ),
      );
}

class _NotificationsMessage extends StatelessWidget {
  const _NotificationsMessage({
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message),
              if (actionLabel != null && onAction != null)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: onAction,
                    child: Text(actionLabel!),
                  ),
                ),
            ],
          ),
        ),
      );
}

class _LearningBookNotificationTile extends StatelessWidget {
  const _LearningBookNotificationTile({
    required this.notification,
    required this.onTap,
  });

  final LearningBookNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final book = notification.book;
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(notification.createdAt.toLocal());
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: Icon(
          notification.isRead
              ? Icons.menu_book_outlined
              : Icons.auto_stories_rounded,
          color: notification.isRead
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.primary,
        ),
        title: Text(
          book.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight:
                notification.isRead ? FontWeight.normal : FontWeight.w700,
          ),
        ),
        subtitle: Text('New book available · ${book.author} · $date'),
        isThreeLine: true,
        onTap: onTap,
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.onTap,
  });

  final EdenNotification notification;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: Icon(
          notification.isRead
              ? Icons.notifications_none_rounded
              : Icons.notifications_active_rounded,
          color: notification.isRead
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.primary,
        ),
        title: Text(
          notification.title,
          style: TextStyle(
            fontWeight:
                notification.isRead ? FontWeight.normal : FontWeight.w700,
          ),
        ),
        subtitle: Text(
          '${notification.message}\n${_formatDate(notification.createdAt)}',
        ),
        isThreeLine: true,
        onTap: onTap,
      ),
    );
  }

  String _formatDate(DateTime value) {
    final local = value.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day $hour:$minute';
  }
}

class _BroadcastNotificationDialog extends StatefulWidget {
  const _BroadcastNotificationDialog();

  @override
  State<_BroadcastNotificationDialog> createState() =>
      _BroadcastNotificationDialogState();
}

class _BroadcastNotificationDialogState
    extends State<_BroadcastNotificationDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _messageController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Notify all users'),
        content: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const ValueKey('notificationTitleField'),
                  controller: _titleController,
                  autofocus: true,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Title'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a title.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('notificationMessageField'),
                  controller: _messageController,
                  maxLength: 4000,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(labelText: 'Message'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a message.'
                      : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('submitBroadcastNotification'),
            onPressed: () {
              if (_formKey.currentState?.validate() != true) return;
              Navigator.pop(
                context,
                (
                  _titleController.text.trim(),
                  _messageController.text.trim(),
                ),
              );
            },
            child: const Text('Send to all'),
          ),
        ],
      );
}
