import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math';

import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'eden_ai_performance_trace.dart';

class EdenConversation {
  const EdenConversation({
    required this.id,
    required this.title,
    required this.mode,
    required this.createdAt,
    required this.updatedAt,
    required this.incognito,
    required this.contextSummary,
    this.depth = EdenAiStudyDepth.standard,
    this.folderId,
    this.archivedAt,
    this.syncStatus = 'local',
  });

  final String id;
  final String title;
  final EdenAiMode mode;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool incognito;
  final String contextSummary;
  final EdenAiStudyDepth depth;
  final String? folderId;
  final DateTime? archivedAt;
  final String syncStatus;
}

class EdenAiFolder {
  const EdenAiFolder({
    required this.id,
    required this.userId,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String userId;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class EdenAiHistorySnapshot {
  const EdenAiHistorySnapshot({
    required this.folders,
    required this.conversations,
    required this.syncPending,
    this.syncIssue,
  });

  final List<EdenAiFolder> folders;
  final List<EdenConversation> conversations;
  final bool syncPending;
  final String? syncIssue;
}

int _conversationDateMillis(Object? value) {
  if (value is int) return value;
  if (value is DateTime) return value.millisecondsSinceEpoch;
  return DateTime.parse(value! as String).toLocal().millisecondsSinceEpoch;
}

String _conversationDateIso(Object? value) {
  final date = value is int
      ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)
      : DateTime.parse(value! as String);
  return date.toUtc().toIso8601String();
}

class EdenAiConversationCloudMapper {
  static Map<String, dynamic> toCloudRow(
    Map<String, Object?> row, {
    required String userId,
  }) =>
      {
        'id': row['id'],
        'user_id': userId,
        'title': row['title'],
        'mode': row['mode'],
        'created_at': _conversationDateIso(row['created_at']),
        'updated_at': _conversationDateIso(row['updated_at']),
        'is_incognito': row['incognito'] == true || row['incognito'] == 1,
        'metadata': {
          'context_summary': row['context_summary'] ?? '',
        },
        'folder_id': row['folder_id'],
        'archived_at': row['archived_at'] == null
            ? null
            : _conversationDateIso(row['archived_at']),
      };

  static Map<String, Object?> fromCloudRow(Map<String, dynamic> row) {
    final metadata = row['metadata'];
    final contextSummary = metadata is Map ? metadata['context_summary'] : null;
    final directFolderId = row['folder_id'];
    final legacyFolderId = metadata is Map ? metadata['folder_id'] : null;
    final folderId = directFolderId is String ? directFolderId : legacyFolderId;

    return {
      'id': row['id'],
      'user_id': row['user_id'],
      'title': row['title'],
      'mode': row['mode'],
      'created_at': _conversationDateMillis(row['created_at']),
      'updated_at': _conversationDateMillis(row['updated_at']),
      'incognito': row['is_incognito'] == true ? 1 : 0,
      'context_summary': contextSummary is String ? contextSummary : '',
      'folder_id': folderId is String ? folderId : null,
      'archived_at': row['archived_at'] == null
          ? null
          : _conversationDateMillis(row['archived_at']),
      'sync_status': 'synced',
    };
  }
}

class EdenAiMemoryHistory {
  const EdenAiMemoryHistory({
    required this.messages,
    required this.isCloudComplete,
  });

  final List<Map<String, Object?>> messages;
  final bool isCloudComplete;
}

class EdenAiInvestigationProgress {
  const EdenAiInvestigationProgress({
    required this.id,
    required this.question,
    required this.mode,
    required this.status,
    required this.evidenceCount,
    required this.findingCount,
    required this.actionCount,
    required this.unresolvedQuestions,
    this.contradictionCount = 0,
    this.completionRationale,
  });

  final String id;
  final String question;
  final String mode;
  final String status;
  final int evidenceCount;
  final int findingCount;
  final int actionCount;
  final int contradictionCount;
  final List<String> unresolvedQuestions;
  final String? completionRationale;

  bool get canResume => status != 'completed';
}

class EdenAiConversationRepository {
  EdenAiConversationRepository(
    UserDatabaseService databaseService, {
    required String userId,
    SupabaseClient? cloudClient,
  })  : _databaseService = databaseService,
        _userId = userId,
        _cloudClient = cloudClient;

  final UserDatabaseService _databaseService;
  final String _userId;
  final SupabaseClient? _cloudClient;
  String? _syncIssue;
  EdenAiMemoryHistory? _memoryHistoryCache;
  DateTime? _memoryHistoryCachedAt;

  String get _pendingStatus => _cloudClient == null ? 'local' : 'pending';

  Future<EdenAiHistorySnapshot> loadHistory({
    bool syncCloud = true,
  }) async {
    final database = await _databaseService.open();
    if (_cloudClient != null && syncCloud) {
      await _pushPending(database);
      await _pullCloud(database);
    }

    final folderRows = await database.query(
      'ai_folders',
      where: 'user_id = ?',
      whereArgs: [_userId],
      orderBy: 'name COLLATE NOCASE',
    );
    final conversationRows = await database.query(
      'ai_conversations',
      where: 'user_id = ? AND incognito = 0',
      whereArgs: [_userId],
      orderBy: 'updated_at DESC',
    );
    final pendingCount = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(*) FROM sync_queue WHERE user_id = ? AND entity_type IN (?, ?)',
          [_userId, 'ai_folder', 'ai_conversation'],
        )) ??
        0;

    return EdenAiHistorySnapshot(
      folders: folderRows.map(_folderFromRow).toList(growable: false),
      conversations:
          conversationRows.map(_conversationFromRow).toList(growable: false),
      syncPending: pendingCount > 0,
      syncIssue: _syncIssue,
    );
  }

  Future<List<EdenAiFolder>> getFolders() async =>
      (await loadHistory()).folders;

  Future<List<EdenConversation>> getConversations({
    int limit = 50,
    int offset = 0,
    bool includeArchived = true,
  }) async {
    final conversations = (await loadHistory()).conversations;
    final filtered = includeArchived
        ? conversations
        : conversations
            .where((conversation) => conversation.archivedAt == null);
    return filtered.skip(offset).take(limit).toList(growable: false);
  }

  Future<EdenConversation?> getConversation(String conversationId) async {
    await loadHistory();
    final database = await _databaseService.open();
    final rows = await database.query(
      'ai_conversations',
      where: 'id = ? AND user_id = ?',
      whereArgs: [conversationId, _userId],
      limit: 1,
    );
    return rows.isEmpty ? null : _conversationFromRow(rows.first);
  }

  Future<EdenAiInvestigationProgress?> loadInvestigationProgress(
    String conversationId,
  ) async {
    final cloudClient = _cloudClient;
    if (cloudClient == null) return null;
    final row = await cloudClient
        .from('research_sessions')
        .select('id, investigation_state')
        .eq('user_id', _userId)
        .eq('conversation_id', conversationId)
        .eq('status', 'active')
        .order('updated_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    final rawState = row['investigation_state'];
    if (rawState is! Map) return null;
    final state = rawState.cast<String, dynamic>();
    final id = row['id'];
    final question = state['originalQuestion'];
    final mode = state['mode'];
    final status = state['status'];
    if (id is! String ||
        question is! String ||
        question.isEmpty ||
        mode is! String ||
        status is! String ||
        status == 'completed') {
      return null;
    }

    List<String> strings(Object? value) => value is List
        ? value.whereType<String>().toList(growable: false)
        : const [];
    int count(Object? value) => value is List ? value.length : 0;
    final actions = state['actions'];
    return EdenAiInvestigationProgress(
      id: id,
      question: question,
      mode: mode,
      status: status,
      evidenceCount: count(state['evidence']),
      findingCount: count(state['findings']),
      actionCount: count(actions),
      contradictionCount: count(state['contradictions']),
      unresolvedQuestions: strings(state['unresolvedQuestions']),
      completionRationale: state['completionRationale'] is String
          ? state['completionRationale'] as String
          : null,
    );
  }

  Future<List<Map<String, Object?>>> getMessages(String conversationId) async {
    final database = await _databaseService.open();
    if (_cloudClient != null) {
      try {
        await _pullMessages(database, conversationId);
        _syncIssue = null;
      } catch (error, stackTrace) {
        _recordSyncIssue(error, stackTrace, 'messages');
      }
    }
    return database.query(
      'ai_messages',
      where: 'conversation_id = ? AND user_id = ?',
      whereArgs: [conversationId, _userId],
      orderBy:
          'CASE WHEN sequence_number IS NULL THEN 1 ELSE 0 END, sequence_number ASC, created_at ASC',
    );
  }

  Future<EdenAiMemoryHistory> getAllUserMessages(
      {EdenAiPerformanceTrace? trace}) async {
    final cached = _memoryHistoryCache;
    final cachedAt = _memoryHistoryCachedAt;
    if (cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < const Duration(minutes: 5)) {
      trace?.record('memory_history_cache',
          fields: const <String, Object?>{'cacheHit': true});
      trace?.record('memory_history_retrieval', fields: <String, Object?>{
        'conversationCount': cached.messages
            .map((message) => message['conversation_id'])
            .whereType<String>()
            .toSet()
            .length,
        'messageCount': cached.messages.length,
        'pageCount': 0,
        'success': cached.isCloudComplete,
      });
      return cached;
    }
    trace?.record('memory_history_cache',
        fields: const <String, Object?>{'cacheHit': false});

    final database = await _databaseService.open();
    final localMessages = trace == null
        ? await database.rawQuery(
            'SELECT m.id, m.conversation_id, m.role, m.content, m.created_at, '
            'm.sequence_number, c.sync_status FROM ai_messages m '
            'JOIN ai_conversations c ON c.id = m.conversation_id '
            'WHERE m.user_id = ? AND c.user_id = ? AND c.incognito = 0 '
            'AND m.role IN (?, ?) '
            'ORDER BY m.created_at ASC, m.sequence_number ASC',
            [_userId, _userId, 'user', 'assistant'],
          )
        : await trace.measure(
            'memory_local_history_retrieval',
            () => database.rawQuery(
              'SELECT m.id, m.conversation_id, m.role, m.content, m.created_at, '
              'm.sequence_number, c.sync_status FROM ai_messages m '
              'JOIN ai_conversations c ON c.id = m.conversation_id '
              'WHERE m.user_id = ? AND c.user_id = ? AND c.incognito = 0 '
              'AND m.role IN (?, ?) '
              'ORDER BY m.created_at ASC, m.sequence_number ASC',
              [_userId, _userId, 'user', 'assistant'],
            ),
          );
    trace?.record('memory_local_history_counts',
        fields: <String, Object?>{'messageCount': localMessages.length});
    final localConversationIds = localMessages
        .map((message) => message['conversation_id'])
        .whereType<String>()
        .toSet();
    final retrievedConversationIds = <String>{...localConversationIds};
    var messages = localMessages;
    var isCloudComplete = _cloudClient == null;
    var remoteMessageCount = 0;
    var pageCount = 0;
    if (_cloudClient != null) {
      final cloudTimer = Stopwatch()..start();
      try {
        final cloudHistory = await Future.wait([
          _fetchAll(
            'ai_conversations',
            'id,incognito',
            excludeIncognito: true,
            onPageFetched: () => pageCount++,
          ),
          _fetchAll(
            'ai_messages',
            'id,user_id,conversation_id,role,content,created_at,sequence_number',
            onPageFetched: () => pageCount++,
          ),
        ]);
        final conversations = cloudHistory[0];
        final conversationIds = conversations
            .map((conversation) => conversation['id'])
            .whereType<String>()
            .toSet();
        retrievedConversationIds.addAll(conversationIds);
        final remoteMessages = cloudHistory[1];
        remoteMessageCount = remoteMessages.length;
        messages = _mergeMemoryMessages(
          localMessages,
          remoteMessages,
          conversationIds,
        );
        isCloudComplete = true;
      } catch (error, stackTrace) {
        _recordSyncIssue(error, stackTrace, 'long-term memory download');
      } finally {
        trace?.record('memory_cloud_history_retrieval',
            durationMs: cloudTimer.elapsedMilliseconds,
            fields: <String, Object?>{
              'pageCount': pageCount,
              'success': isCloudComplete,
            });
      }
    }

    final history = EdenAiMemoryHistory(
      messages: messages,
      isCloudComplete: isCloudComplete,
    );
    if (isCloudComplete) {
      _memoryHistoryCache = history;
      _memoryHistoryCachedAt = DateTime.now();
    }
    trace?.record('memory_history_retrieval', fields: <String, Object?>{
      'conversationCount': retrievedConversationIds.length,
      'localConversationCount': localConversationIds.length,
      'messageCount': messages.length,
      'localMessageCount': localMessages.length,
      'remoteMessageCount': remoteMessageCount,
      'pageCount': pageCount,
      'success': isCloudComplete,
    });
    return history;
  }

  Future<void> createConversation(EdenConversation conversation,
      {EdenAiPerformanceTrace? trace, bool syncCloud = true}) async {
    if (conversation.incognito) return;
    final database = await _databaseService.open();
    final createTimer = Stopwatch()..start();
    await database.transaction((transaction) async {
      await transaction.insert(
        'ai_conversations',
        _conversationValues(conversation, syncStatus: _pendingStatus),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _enqueue(
        transaction,
        entityType: 'ai_conversation',
        entityId: conversation.id,
        operation: 'upsert',
        payload: _conversationCloudValues(
          _conversationValues(conversation),
        ),
      );
    });
    trace?.record('local_conversation_creation',
        durationMs: createTimer.elapsedMilliseconds);
    if (syncCloud) await _pushPending(database, trace: trace);
  }

  Future<void> syncPendingChanges({EdenAiPerformanceTrace? trace}) async {
    final database = await _databaseService.open();
    await _pushPending(database, trace: trace);
  }

  Future<int> saveMessage({
    required String id,
    required String conversationId,
    required String role,
    required String content,
    required String status,
  }) async {
    final database = await _databaseService.open();
    final conversations = await database.query(
      'ai_conversations',
      columns: ['id'],
      where: 'id = ? AND user_id = ?',
      whereArgs: [conversationId, _userId],
      limit: 1,
    );
    if (conversations.isEmpty) return 0;
    final highestSequence = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT MAX(sequence_number) FROM ai_messages WHERE conversation_id = ? AND user_id = ?',
          [conversationId, _userId],
        )) ??
        0;
    final messageCount = Sqflite.firstIntValue(await database.rawQuery(
          'SELECT COUNT(*) FROM ai_messages WHERE conversation_id = ? AND user_id = ?',
          [conversationId, _userId],
        )) ??
        0;
    final result = await database.insert(
      'ai_messages',
      {
        'id': id,
        'user_id': _userId,
        'conversation_id': conversationId,
        'role': role,
        'content': content,
        'status': status,
        'created_at': DateTime.now().millisecondsSinceEpoch,
        'sequence_number': max(highestSequence, messageCount) + 1,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _memoryHistoryCache = null;
    _memoryHistoryCachedAt = null;
    return result;
  }

  Future<void> replaceMessagePair({
    required String userMessageId,
    required String assistantMessageId,
    required String conversationId,
    required int userSequenceNumber,
    required String question,
    required String answer,
    required String answerStatus,
  }) async {
    final database = await _databaseService.open();
    await database.transaction((transaction) async {
      final conversations = await transaction.query(
        'ai_conversations',
        columns: ['id'],
        where: 'id = ? AND user_id = ?',
        whereArgs: [conversationId, _userId],
        limit: 1,
      );
      if (conversations.isEmpty) {
        throw StateError('Conversation $conversationId no longer exists');
      }

      await _replaceLocalMessage(
        transaction,
        id: userMessageId,
        conversationId: conversationId,
        role: 'user',
        content: question,
        sequenceNumber: userSequenceNumber,
      );
      await _replaceLocalMessage(
        transaction,
        id: assistantMessageId,
        conversationId: conversationId,
        role: 'assistant',
        content: answer,
        sequenceNumber: userSequenceNumber + 1,
        status: answerStatus,
      );
    });
    _memoryHistoryCache = null;
    _memoryHistoryCachedAt = null;
  }

  Future<void> _replaceLocalMessage(
    Transaction transaction, {
    required String id,
    required String conversationId,
    required String role,
    required String content,
    required int sequenceNumber,
    String status = 'complete',
  }) async {
    final values = {
      'content': content,
      'status': status,
      'sequence_number': sequenceNumber,
    };
    final updated = await transaction.update(
      'ai_messages',
      values,
      where: 'id = ? AND conversation_id = ? AND user_id = ? AND role = ?',
      whereArgs: [id, conversationId, _userId, role],
    );
    if (updated > 0) return;

    await transaction.insert('ai_messages', {
      'id': id,
      'user_id': _userId,
      'conversation_id': conversationId,
      'role': role,
      ...values,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> renameConversation(String conversationId, String title) async {
    final database = await _databaseService.open();
    await database.transaction((transaction) async {
      final rows = await transaction.query(
        'ai_conversations',
        where: 'id = ? AND user_id = ? AND incognito = 0',
        whereArgs: [conversationId, _userId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      await transaction.update(
        'ai_conversations',
        {
          'title': title,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
          'sync_status': _pendingStatus,
        },
        where: 'id = ? AND user_id = ?',
        whereArgs: [conversationId, _userId],
      );
      final updated = await _conversationRow(transaction, conversationId);
      await _enqueueConversation(transaction, updated);
    });
    await _pushPending(database);
  }

  Future<void> deleteConversation(String conversationId) async {
    final database = await _databaseService.open();
    await database.transaction((transaction) async {
      final rows = await transaction.query(
        'ai_conversations',
        where: 'id = ? AND user_id = ? AND incognito = 0',
        whereArgs: [conversationId, _userId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      await _enqueue(
        transaction,
        entityType: 'ai_conversation',
        entityId: conversationId,
        operation: 'delete',
        payload: const {},
      );
      await transaction.delete(
        'ai_messages',
        where: 'conversation_id = ? AND user_id = ?',
        whereArgs: [conversationId, _userId],
      );
      await transaction.delete(
        'ai_conversations',
        where: 'id = ? AND user_id = ?',
        whereArgs: [conversationId, _userId],
      );
    });
    await _pushPending(database);
  }

  Future<EdenAiFolder> createFolder(String name) async {
    final normalizedName = _validateFolderName(name);
    final database = await _databaseService.open();
    final now = DateTime.now().toUtc();
    final folder = EdenAiFolder(
      id: _newId(),
      userId: _userId,
      name: normalizedName,
      createdAt: now,
      updatedAt: now,
    );
    await database.transaction((transaction) async {
      await transaction.insert('ai_folders', {
        'id': folder.id,
        'user_id': _userId,
        'name': folder.name,
        'created_at': now.millisecondsSinceEpoch,
        'updated_at': now.millisecondsSinceEpoch,
        'sync_status': _pendingStatus,
      });
      await _enqueueFolder(transaction, folder);
    });
    await _pushPending(database);
    return folder;
  }

  Future<void> renameFolder(String folderId, String name) async {
    final normalizedName = _validateFolderName(name);
    final database = await _databaseService.open();
    await database.transaction((transaction) async {
      final rows = await transaction.query(
        'ai_folders',
        where: 'id = ? AND user_id = ?',
        whereArgs: [folderId, _userId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final updatedAt = DateTime.now().toUtc();
      await transaction.update(
        'ai_folders',
        {
          'name': normalizedName,
          'updated_at': updatedAt.millisecondsSinceEpoch,
          'sync_status': _pendingStatus,
        },
        where: 'id = ? AND user_id = ?',
        whereArgs: [folderId, _userId],
      );
      await _enqueueFolder(
        transaction,
        _folderFromRow(
          (await transaction.query(
            'ai_folders',
            where: 'id = ? AND user_id = ?',
            whereArgs: [folderId, _userId],
            limit: 1,
          ))
              .single,
        ),
      );
    });
    await _pushPending(database);
  }

  Future<void> deleteFolder(String folderId) async {
    final database = await _databaseService.open();
    await database.transaction((transaction) async {
      final folders = await transaction.query(
        'ai_folders',
        where: 'id = ? AND user_id = ?',
        whereArgs: [folderId, _userId],
        limit: 1,
      );
      if (folders.isEmpty) return;
      final conversations = await transaction.query(
        'ai_conversations',
        where: 'folder_id = ? AND user_id = ?',
        whereArgs: [folderId, _userId],
      );
      for (final conversation in conversations) {
        await transaction.update(
          'ai_conversations',
          {
            'folder_id': null,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
            'sync_status': _pendingStatus,
          },
          where: 'id = ? AND user_id = ?',
          whereArgs: [conversation['id'], _userId],
        );
        await _enqueueConversation(
          transaction,
          await _conversationRow(transaction, conversation['id']! as String),
        );
      }
      await _enqueue(
        transaction,
        entityType: 'ai_folder',
        entityId: folderId,
        operation: 'delete',
        payload: const {},
      );
      await transaction.delete(
        'ai_folders',
        where: 'id = ? AND user_id = ?',
        whereArgs: [folderId, _userId],
      );
    });
    await _pushPending(database);
  }

  Future<void> moveConversationToFolder(
    String conversationId,
    String? folderId,
  ) async {
    final database = await _databaseService.open();
    await database.transaction((transaction) async {
      if (folderId != null) {
        final folders = await transaction.query(
          'ai_folders',
          where: 'id = ? AND user_id = ?',
          whereArgs: [folderId, _userId],
          limit: 1,
        );
        if (folders.isEmpty) {
          throw ArgumentError.value(folderId, 'folderId', 'Folder not found');
        }
      }
      final conversations = await transaction.query(
        'ai_conversations',
        where: 'id = ? AND user_id = ? AND incognito = 0',
        whereArgs: [conversationId, _userId],
        limit: 1,
      );
      if (conversations.isEmpty) return;
      await transaction.update(
        'ai_conversations',
        {
          'folder_id': folderId,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
          'sync_status': _pendingStatus,
        },
        where: 'id = ? AND user_id = ?',
        whereArgs: [conversationId, _userId],
      );
      await _enqueueConversation(
        transaction,
        await _conversationRow(transaction, conversationId),
      );
    });
    await _pushPending(database);
  }

  Future<void> archiveConversation(String conversationId) =>
      _setArchived(conversationId, DateTime.now().toUtc());

  Future<void> restoreConversation(String conversationId) =>
      _setArchived(conversationId, null);

  Future<void> _setArchived(String conversationId, DateTime? archivedAt) async {
    final database = await _databaseService.open();
    await database.transaction((transaction) async {
      final rows = await transaction.query(
        'ai_conversations',
        where: 'id = ? AND user_id = ? AND incognito = 0',
        whereArgs: [conversationId, _userId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      await transaction.update(
        'ai_conversations',
        {
          'archived_at': archivedAt?.millisecondsSinceEpoch,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
          'sync_status': _pendingStatus,
        },
        where: 'id = ? AND user_id = ?',
        whereArgs: [conversationId, _userId],
      );
      await _enqueueConversation(
        transaction,
        await _conversationRow(transaction, conversationId),
      );
    });
    await _pushPending(database);
  }

  Future<void> _pushPending(Database database,
      {EdenAiPerformanceTrace? trace}) async {
    if (_cloudClient == null) return;
    trace?.record('pending_cloud_sync_started');
    final syncTimer = Stopwatch()..start();
    final queue = await database.query(
      'sync_queue',
      where: 'user_id = ? AND entity_type IN (?, ?)',
      whereArgs: [_userId, 'ai_folder', 'ai_conversation'],
      orderBy: 'id ASC',
    );
    for (final item in queue) {
      final entityType = item['entity_type']! as String;
      final entityId = item['entity_id']! as String;
      final operation = item['operation']! as String;
      try {
        await _applyRemoteOperation(
          entityType: entityType,
          entityId: entityId,
          operation: operation,
          payload:
              jsonDecode(item['payload']! as String) as Map<String, dynamic>,
        );
        if (operation != 'delete') {
          await database.update(
            entityType == 'ai_folder' ? 'ai_folders' : 'ai_conversations',
            {'sync_status': 'synced'},
            where: 'id = ? AND user_id = ?',
            whereArgs: [entityId, _userId],
          );
        }
        await database.delete(
          'sync_queue',
          where: 'id = ?',
          whereArgs: [item['id']],
        );
      } catch (error, stackTrace) {
        await database.rawUpdate(
          'UPDATE sync_queue SET retry_count = retry_count + 1 WHERE id = ?',
          [item['id']],
        );
        _recordSyncIssue(error, stackTrace, '$entityType $operation');
        trace?.record('pending_cloud_sync',
            durationMs: syncTimer.elapsedMilliseconds,
            fields: const <String, Object?>{'success': false});
        return;
      }
    }
    _syncIssue = null;
    trace?.record('pending_cloud_sync',
        durationMs: syncTimer.elapsedMilliseconds,
        fields: const <String, Object?>{'success': true});
  }

  Future<void> _applyRemoteOperation({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    final table = entityType == 'ai_folder' ? 'ai_folders' : 'ai_conversations';
    if (operation == 'delete') {
      await _cloudClient!
          .from(table)
          .delete()
          .eq('id', entityId)
          .eq('user_id', _userId);
      return;
    }
    if (operation != 'upsert') {
      throw StateError('Unsupported Eden AI sync operation: $operation');
    }
    if (payload['user_id'] != _userId) {
      throw StateError('Cannot sync an Eden AI record owned by another user');
    }
    await _cloudClient!.from(table).upsert(payload);
  }

  Future<void> _pullCloud(Database database) async {
    try {
      final remoteFolders = await _fetchAll('ai_folders', '*');
      final remoteConversations =
          await _fetchAll('ai_conversations', '*', excludeIncognito: true);
      final pendingFolderIds = await _pendingIds(database, 'ai_folder');
      final pendingConversationIds =
          await _pendingIds(database, 'ai_conversation');
      final remoteFolderIds = remoteFolders.map((row) => row['id']).toSet();
      final remoteConversationIds =
          remoteConversations.map((row) => row['id']).toSet();

      for (final row in remoteFolders) {
        if (pendingFolderIds.contains(row['id'])) continue;
        await database.insert(
          'ai_folders',
          {
            'id': row['id'],
            'user_id': row['user_id'],
            'name': row['name'],
            'created_at': _dateMillis(row['created_at']),
            'updated_at': _dateMillis(row['updated_at']),
            'sync_status': 'synced',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final row in remoteConversations) {
        if (pendingConversationIds.contains(row['id'])) continue;
        await database.insert(
          'ai_conversations',
          _conversationFromCloud(row),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      final localFolders = await database.query(
        'ai_folders',
        columns: ['id'],
        where: 'user_id = ? AND sync_status = ?',
        whereArgs: [_userId, 'synced'],
      );
      for (final row in localFolders) {
        final id = row['id'] as String;
        if (!remoteFolderIds.contains(id) && !pendingFolderIds.contains(id)) {
          await database.update(
            'ai_conversations',
            {'folder_id': null},
            where: 'folder_id = ? AND user_id = ? AND sync_status = ?',
            whereArgs: [id, _userId, 'synced'],
          );
          await database.delete(
            'ai_folders',
            where: 'id = ? AND user_id = ?',
            whereArgs: [id, _userId],
          );
        }
      }
      final localConversations = await database.query(
        'ai_conversations',
        columns: ['id'],
        where: 'user_id = ? AND sync_status = ?',
        whereArgs: [_userId, 'synced'],
      );
      for (final row in localConversations) {
        final id = row['id'] as String;
        if (!remoteConversationIds.contains(id) &&
            !pendingConversationIds.contains(id)) {
          await database.delete(
            'ai_messages',
            where: 'conversation_id = ? AND user_id = ?',
            whereArgs: [id, _userId],
          );
          await database.delete(
            'ai_conversations',
            where: 'id = ? AND user_id = ?',
            whereArgs: [id, _userId],
          );
        }
      }
      _syncIssue = null;
    } catch (error, stackTrace) {
      _recordSyncIssue(error, stackTrace, 'history download');
    }
  }

  Future<List<Map<String, dynamic>>> _fetchAll(
    String table,
    String columns, {
    bool excludeIncognito = false,
    void Function()? onPageFetched,
  }) async {
    const pageSize = 1000;
    final result = <Map<String, dynamic>>[];
    var offset = 0;
    while (true) {
      dynamic query =
          _cloudClient!.from(table).select(columns).eq('user_id', _userId);
      if (excludeIncognito) query = query.eq('is_incognito', false);
      final page = await query.range(offset, offset + pageSize - 1)
          as List<Map<String, dynamic>>;
      onPageFetched?.call();
      result.addAll(page);
      if (page.length < pageSize) return result;
      offset += pageSize;
    }
  }

  Future<Set<String>> _pendingIds(Database database, String entityType) async {
    final rows = await database.query(
      'sync_queue',
      columns: ['entity_id'],
      where: 'user_id = ? AND entity_type = ?',
      whereArgs: [_userId, entityType],
    );
    return rows.map((row) => row['entity_id']! as String).toSet();
  }

  Future<void> _pullMessages(
    Database database,
    String conversationId,
  ) async {
    final remoteRows = await _cloudClient!
        .from('ai_messages')
        .select(
            'id,user_id,conversation_id,role,content,created_at,sequence_number')
        .eq('user_id', _userId)
        .eq('conversation_id', conversationId)
        .order('sequence_number')
        .order('created_at');
    final localRows = await database.query(
      'ai_messages',
      where: 'conversation_id = ? AND user_id = ?',
      whereArgs: [conversationId, _userId],
      orderBy:
          'CASE WHEN sequence_number IS NULL THEN 1 ELSE 0 END, sequence_number ASC, created_at ASC',
    );
    final matchedLocalIds = <String>{};
    for (final remote in remoteRows) {
      final match = localRows.cast<Map<String, Object?>>().where((local) {
        return !matchedLocalIds.contains(local['id']) &&
            local['role'] == remote['role'] &&
            local['content'] == remote['content'];
      }).firstOrNull;
      if (match != null) {
        matchedLocalIds.add(match['id']! as String);
        final sequenceNumber = remote['sequence_number'];
        if (sequenceNumber is int) {
          await database.update(
            'ai_messages',
            {'sequence_number': sequenceNumber},
            where: 'id = ? AND user_id = ?',
            whereArgs: [match['id'], _userId],
          );
        }
        continue;
      }
      await database.insert(
        'ai_messages',
        {
          'id': remote['id'],
          'user_id': remote['user_id'],
          'conversation_id': remote['conversation_id'],
          'role': remote['role'],
          'content': remote['content'],
          'status': 'complete',
          'created_at': _dateMillis(remote['created_at']),
          'sequence_number': remote['sequence_number'],
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }

  Future<Map<String, Object?>> _conversationRow(
    DatabaseExecutor database,
    String conversationId,
  ) async {
    final rows = await database.query(
      'ai_conversations',
      where: 'id = ? AND user_id = ?',
      whereArgs: [conversationId, _userId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Conversation $conversationId no longer exists');
    }
    return rows.first;
  }

  Future<void> _enqueueConversation(
    DatabaseExecutor database,
    Map<String, Object?> row,
  ) =>
      _enqueue(
        database,
        entityType: 'ai_conversation',
        entityId: row['id']! as String,
        operation: 'upsert',
        payload: _conversationCloudValues(row),
      );

  Future<void> _enqueueFolder(
    DatabaseExecutor database,
    EdenAiFolder folder,
  ) =>
      _enqueue(
        database,
        entityType: 'ai_folder',
        entityId: folder.id,
        operation: 'upsert',
        payload: {
          'id': folder.id,
          'user_id': _userId,
          'name': folder.name,
          'created_at': folder.createdAt.toUtc().toIso8601String(),
          'updated_at': folder.updatedAt.toUtc().toIso8601String(),
        },
      );

  Future<void> _enqueue(
    DatabaseExecutor database, {
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    if (_cloudClient == null) return;
    await database.insert('sync_queue', {
      'user_id': _userId,
      'entity_type': entityType,
      'entity_id': entityId,
      'operation': operation,
      'payload': jsonEncode(payload),
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'retry_count': 0,
    });
  }

  Map<String, Object?> _conversationValues(
    EdenConversation conversation, {
    String syncStatus = 'synced',
  }) =>
      {
        'id': conversation.id,
        'user_id': _userId,
        'title': conversation.title,
        'mode': conversation.mode.apiValue,
        'created_at': conversation.createdAt.millisecondsSinceEpoch,
        'updated_at': conversation.updatedAt.millisecondsSinceEpoch,
        'incognito': conversation.incognito ? 1 : 0,
        'context_summary': conversation.contextSummary,
        'folder_id': conversation.folderId,
        'archived_at': conversation.archivedAt?.millisecondsSinceEpoch,
        'sync_status': syncStatus,
      };

  Map<String, dynamic> _conversationCloudValues(Map<String, Object?> row) =>
      EdenAiConversationCloudMapper.toCloudRow(row, userId: _userId);

  Map<String, Object?> _conversationFromCloud(Map<String, dynamic> row) =>
      EdenAiConversationCloudMapper.fromCloudRow(row);

  EdenConversation _conversationFromRow(Map<String, Object?> row) =>
      EdenConversation(
        id: row['id']! as String,
        title: row['title']! as String,
        mode: EdenAiModeContract.fromStoredValue(row['mode']),
        depth: row['depth'] == 'deep'
            ? EdenAiStudyDepth.deep
            : EdenAiStudyDepth.standard,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        updatedAt:
            DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
        incognito: row['incognito'] == 1 || row['incognito'] == true,
        contextSummary: row['context_summary'] as String? ?? '',
        folderId: row['folder_id'] as String?,
        archivedAt: row['archived_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(row['archived_at']! as int),
        syncStatus: row['sync_status'] as String? ?? 'local',
      );

  EdenAiFolder _folderFromRow(Map<String, Object?> row) => EdenAiFolder(
        id: row['id']! as String,
        userId: row['user_id']! as String,
        name: row['name']! as String,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        updatedAt:
            DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
      );

  String _validateFolderName(String value) {
    final name = value.trim();
    if (name.isEmpty || name.length > 80) {
      throw ArgumentError.value(
        value,
        'name',
        'Folder names must be between 1 and 80 characters',
      );
    }
    return name;
  }

  String _newId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex =
        bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  List<Map<String, Object?>> _mergeMemoryMessages(
    List<Map<String, Object?>> localMessages,
    List<Map<String, dynamic>> remoteMessages,
    Set<String> conversationIds,
  ) {
    final messages = <Map<String, Object?>>[];
    final remoteCounts = <String, int>{};
    for (final remote in remoteMessages) {
      final conversationId = remote['conversation_id'];
      final role = remote['role'];
      if (conversationId is! String ||
          !conversationIds.contains(conversationId) ||
          (role != 'user' && role != 'assistant')) {
        continue;
      }
      final message = <String, Object?>{
        'id': remote['id'],
        'conversation_id': conversationId,
        'role': role,
        'content': remote['content'],
        'created_at': _dateMillis(remote['created_at']),
        'sequence_number': remote['sequence_number'],
      };
      messages.add(message);
      final key = _memoryMessageKey(message);
      remoteCounts.update(key, (count) => count + 1, ifAbsent: () => 1);
    }

    for (final local in localMessages) {
      if (local['sync_status'] == 'synced' &&
          !conversationIds.contains(local['conversation_id'])) {
        continue;
      }
      final key = _memoryMessageKey(local);
      final duplicateCount = remoteCounts[key] ?? 0;
      if (duplicateCount > 0) {
        remoteCounts[key] = duplicateCount - 1;
      } else {
        messages.add(local);
      }
    }

    messages.sort((first, second) {
      final timeOrder = _dateMillis(first['created_at'])
          .compareTo(_dateMillis(second['created_at']));
      if (timeOrder != 0) return timeOrder;

      final firstSequence = first['sequence_number'];
      final secondSequence = second['sequence_number'];
      if (firstSequence is num && secondSequence is num) {
        return firstSequence.compareTo(secondSequence);
      }
      if (firstSequence is num) return -1;
      if (secondSequence is num) return 1;
      return '${first['id']}'.compareTo('${second['id']}');
    });
    return messages;
  }

  String _memoryMessageKey(Map<String, Object?> message) => jsonEncode([
        message['conversation_id'],
        message['role'],
        message['content'],
      ]);

  int _dateMillis(Object? value) {
    return _conversationDateMillis(value);
  }

  void _recordSyncIssue(Object error, StackTrace stackTrace, String operation) {
    _syncIssue = 'Some chat history changes are waiting to sync.';
    developer.log(
      'Eden AI $operation sync failed',
      name: 'EdenAiConversationRepository',
      error: error,
      stackTrace: stackTrace,
    );
  }
}
