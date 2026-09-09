import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/notification.dart';

class NotificationRepository {
  NotificationRepository(this._client);

  final SupabaseClient _client;

  Future<List<EdenNotification>> load() async {
    if (_client.auth.currentUser == null) return const [];
    final rows = await _client.from('notifications').select('id, title, message, is_read, created_at').order('created_at', ascending: false);
    return rows.map((row) => _fromRow(row)).toList();
  }

  Future<void> markRead(String id) async {
    await _client.from('notifications').update({'is_read': true, 'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
  }

  Future<void> markAllRead() async {
    final user = _client.auth.currentUser;
    if (user == null) return;
    await _client.from('notifications').update({'is_read': true, 'read_at': DateTime.now().toUtc().toIso8601String()}).eq('user_id', user.id).eq('is_read', false);
  }

  EdenNotification _fromRow(Map<String, dynamic> row) => EdenNotification(
        id: '${row['id']}',
        title: '${row['title'] ?? ''}',
        message: '${row['message'] ?? ''}',
        isRead: row['is_read'] == true,
        createdAt: DateTime.tryParse('${row['created_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
      );
}