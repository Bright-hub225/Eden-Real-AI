import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/notification.dart';

abstract interface class NotificationDataSource {
  Future<List<EdenNotification>> load();

  Stream<List<EdenNotification>> watch(String userId);

  Future<void> markRead(String id);

  Future<void> markAllRead();

  Future<int> broadcastNotification({
    required String title,
    required String message,
  });
}

class NotificationRepository implements NotificationDataSource {
  NotificationRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<EdenNotification>> load() async {
    if (_client.auth.currentUser == null) return const [];
    final rows = await _client
        .from('notifications')
        .select('id, title, message, is_read, created_at')
        .order('created_at', ascending: false);
    return rows.map((row) => _fromRow(row)).toList();
  }

  @override
  Stream<List<EdenNotification>> watch(String userId) => _client
      .from('notifications')
      .stream(primaryKey: const ['id'])
      .eq('user_id', userId)
      .order('created_at', ascending: false)
      .map((rows) => rows.map(_fromRow).toList());

  @override
  Future<void> markRead(String id) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('Sign in to update notifications.');
    await _client
        .from('notifications')
        .update({
          'is_read': true,
          'read_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .eq('user_id', userId);
  }

  @override
  Future<void> markAllRead() async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in to update notifications.');
    await _client
        .from('notifications')
        .update({
          'is_read': true,
          'read_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('user_id', user.id)
        .eq('is_read', false);
  }

  @override
  Future<int> broadcastNotification({
    required String title,
    required String message,
  }) async {
    if (_client.auth.currentUser == null) {
      throw StateError('Sign in with an administrator account to send this.');
    }
    final normalizedTitle = title.trim();
    final normalizedMessage = message.trim();
    if (normalizedTitle.isEmpty || normalizedTitle.length > 120) {
      throw ArgumentError.value(title, 'title', 'Use 1 to 120 characters.');
    }
    if (normalizedMessage.isEmpty || normalizedMessage.length > 4000) {
      throw ArgumentError.value(
        message,
        'message',
        'Use 1 to 4000 characters.',
      );
    }

    final result = await _client.rpc(
      'admin_broadcast_notification',
      params: {
        'p_title': normalizedTitle,
        'p_message': normalizedMessage,
      },
    );
    if (result is int) return result;
    if (result is num) return result.toInt();
    throw const FormatException(
      'Notification broadcast returned an invalid recipient count.',
    );
  }

  EdenNotification _fromRow(Map<String, dynamic> row) => EdenNotification(
        id: '${row['id']}',
        title: '${row['title'] ?? ''}',
        message: '${row['message'] ?? ''}',
        isRead: row['is_read'] == true,
        createdAt: DateTime.tryParse('${row['created_at']}') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}
