import 'package:sqflite/sqflite.dart';

import '../../../core/database/user_database_service.dart';
import '../domain/eden_ai_models.dart';

class EdenConversation {
  const EdenConversation({required this.id, required this.title, required this.mode, required this.createdAt, required this.updatedAt, required this.incognito, required this.contextSummary});

  final String id;
  final String title;
  final EdenAiMode mode;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool incognito;
  final String contextSummary;
}

class EdenAiConversationRepository {
  EdenAiConversationRepository(this._service, {required this.userId});

  final UserDatabaseService _service;
  final String? userId;

  bool get isAccountAvailable => userId != null && userId!.isNotEmpty;

  Future<void> createConversation(EdenConversation conversation) async {
    if (conversation.incognito || !isAccountAvailable) return;
    final database = await _service.open();
    await database.insert('ai_conversations', _conversationValues(conversation), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<EdenConversation>> getConversations({int limit = 30, int offset = 0}) async {
    if (!isAccountAvailable) return const [];
    final database = await _service.open();
    final rows = await database.query('ai_conversations', where: 'user_id = ?', whereArgs: [userId], orderBy: 'updated_at DESC', limit: limit, offset: offset);
    return rows.map(_conversationFromRow).toList();
  }

  Future<void> renameConversation(String id, String title) async {
    if (!isAccountAvailable) return;
    final database = await _service.open();
    await database.update('ai_conversations', {'title': title, 'updated_at': DateTime.now().millisecondsSinceEpoch}, where: 'id = ? AND user_id = ?', whereArgs: [id, userId]);
  }

  Future<void> deleteConversation(String id) async {
    if (!isAccountAvailable) return;
    final database = await _service.open();
    await database.delete('ai_conversations', where: 'id = ? AND user_id = ?', whereArgs: [id, userId]);
  }

  Future<int> saveMessage({required String id, required String conversationId, required String role, required String content, required String status}) async {
    if (!isAccountAvailable) return 0;
    final database = await _service.open();
    final conversation = await database.query('ai_conversations', columns: ['id'], where: 'id = ? AND user_id = ?', whereArgs: [conversationId, userId], limit: 1);
    if (conversation.isEmpty) return 0;
    return database.insert('ai_messages', {'id': id, 'user_id': userId, 'conversation_id': conversationId, 'role': role, 'content': content, 'status': status, 'created_at': DateTime.now().millisecondsSinceEpoch});
  }

  Future<List<Map<String, Object?>>> getMessages(String conversationId) async {
    if (!isAccountAvailable) return const [];
    final database = await _service.open();
    return database.query('ai_messages', where: 'conversation_id = ? AND user_id = ?', whereArgs: [conversationId, userId], orderBy: 'created_at ASC');
  }

  Map<String, Object?> _conversationValues(EdenConversation conversation) => {
    'id': conversation.id,
    'user_id': userId,
    'title': conversation.title,
    'mode': conversation.mode.name,
    'created_at': conversation.createdAt.millisecondsSinceEpoch,
    'updated_at': conversation.updatedAt.millisecondsSinceEpoch,
    'incognito': conversation.incognito ? 1 : 0,
    'context_summary': conversation.contextSummary,
    'sync_status': 'local',
  };

  EdenConversation _conversationFromRow(Map<String, Object?> row) => EdenConversation(
    id: '${row['id']}',
    title: '${row['title']}',
    mode: EdenAiMode.values.firstWhere((mode) => mode.name == row['mode'], orElse: () => EdenAiMode.ask),
    createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
    incognito: row['incognito'] == 1,
    contextSummary: '${row['context_summary']}',
  );
}
