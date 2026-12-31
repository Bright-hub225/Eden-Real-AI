import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/eden_ai/data/eden_ai_conversation_repository.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryUserDatabaseService extends UserDatabaseService {
  _MemoryUserDatabaseService(this.database);

  final Database database;

  @override
  Future<Database> open() async => database;
}

void main() {
  late Database database;
  late EdenAiConversationRepository repository;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    database = await databaseFactory.openDatabase(inMemoryDatabasePath);
    await database.execute(
      'CREATE TABLE ai_folders (id TEXT PRIMARY KEY, user_id TEXT NOT NULL, name TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, sync_status TEXT NOT NULL DEFAULT "local")',
    );
    await database.execute(
      'CREATE UNIQUE INDEX idx_test_folder_name ON ai_folders(user_id, name COLLATE NOCASE)',
    );
    await database.execute(
      'CREATE TABLE ai_conversations (id TEXT PRIMARY KEY, user_id TEXT, title TEXT NOT NULL, mode TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, incognito INTEGER NOT NULL DEFAULT 0, context_summary TEXT NOT NULL DEFAULT "", folder_id TEXT, archived_at INTEGER, sync_status TEXT NOT NULL DEFAULT "local")',
    );
    await database.execute(
      'CREATE TABLE ai_messages (id TEXT PRIMARY KEY, user_id TEXT, conversation_id TEXT NOT NULL, role TEXT NOT NULL, content TEXT NOT NULL, status TEXT NOT NULL, created_at INTEGER NOT NULL, sequence_number INTEGER)',
    );
    await database.execute(
      'CREATE TABLE sync_queue (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, operation TEXT NOT NULL, payload TEXT NOT NULL, created_at INTEGER NOT NULL, retry_count INTEGER NOT NULL DEFAULT 0)',
    );
    repository = EdenAiConversationRepository(
      _MemoryUserDatabaseService(database),
      userId: 'user-1',
    );
  });

  tearDown(() async {
    await database.close();
  });

  test('folders move, archive, restore, and unfile chats without deleting them',
      () async {
    await repository.createConversation(_conversation('chat-1'));
    final folder = await repository.createFolder('Sermon notes');
    await repository.renameFolder(folder.id, 'Bible study');

    await repository.moveConversationToFolder('chat-1', folder.id);
    var history = await repository.loadHistory();
    expect(history.folders.single.name, 'Bible study');
    expect(history.conversations.single.folderId, folder.id);

    await repository.archiveConversation('chat-1');
    history = await repository.loadHistory();
    expect(history.conversations.single.archivedAt, isNotNull);
    expect(
      await repository.getConversations(includeArchived: false),
      isEmpty,
    );

    await repository.restoreConversation('chat-1');
    await repository.deleteFolder(folder.id);
    history = await repository.loadHistory();
    expect(history.folders, isEmpty);
    expect(history.conversations.single.folderId, isNull);
    expect(history.conversations.single.archivedAt, isNull);
  });

  test('conversation cloud mapping uses production columns and metadata', () {
    final payload = EdenAiConversationCloudMapper.toCloudRow({
      'id': 'chat-1',
      'title': 'A conversation',
      'mode': 'ask',
      'created_at': 1795132800000,
      'updated_at': 1795132800000,
      'incognito': 0,
      'context_summary': 'A short context',
      'folder_id': 'folder-1',
      'archived_at': null,
    }, userId: 'user-1');

    expect(payload['user_id'], 'user-1');
    expect(payload['is_incognito'], isFalse);
    expect(payload['metadata'], {
      'context_summary': 'A short context',
    });
    expect(payload['folder_id'], 'folder-1');
    expect(payload.keys, isNot(contains('incognito')));
    expect(payload.keys, isNot(contains('context_summary')));
  });

  test('conversation cloud retrieval restores both privacy values and metadata',
      () {
    final normal = EdenAiConversationCloudMapper.fromCloudRow({
      'id': 'chat-1',
      'user_id': 'user-1',
      'title': 'A conversation',
      'mode': 'ask',
      'created_at': '2026-11-20T00:00:00Z',
      'updated_at': '2026-11-20T00:00:00Z',
      'is_incognito': false,
      'metadata': {
        'context_summary': 'A short context',
        'folder_id': 'folder-1',
      },
      'archived_at': null,
    });
    final incognito = EdenAiConversationCloudMapper.fromCloudRow({
      'id': 'private-chat',
      'user_id': 'user-1',
      'title': 'Private conversation',
      'mode': 'ask',
      'created_at': '2026-11-20T00:00:00Z',
      'updated_at': '2026-11-20T00:00:00Z',
      'is_incognito': true,
      'metadata': {},
      'archived_at': null,
    });

    expect(normal['incognito'], 0);
    expect(normal['context_summary'], 'A short context');
    expect(normal['folder_id'], 'folder-1');
    expect(incognito['incognito'], 1);
    expect(incognito['context_summary'], '');
    expect(incognito['folder_id'], isNull);
  });

  test('history is scoped to its owner and incognito chats are not stored',
      () async {
    await repository.createConversation(_conversation('chat-user-1'));
    await repository.createConversation(
      _conversation('incognito-chat', incognito: true),
    );
    final otherUserRepository = EdenAiConversationRepository(
      _MemoryUserDatabaseService(database),
      userId: 'user-2',
    );
    await otherUserRepository.createConversation(_conversation('chat-user-2'));

    final userOneHistory = await repository.loadHistory();
    final userTwoHistory = await otherUserRepository.loadHistory();
    expect(
      userOneHistory.conversations.map((conversation) => conversation.id),
      ['chat-user-1'],
    );
    expect(
      userTwoHistory.conversations.map((conversation) => conversation.id),
      ['chat-user-2'],
    );
  });

  test('saved message order uses the local sequence number', () async {
    await repository.createConversation(_conversation('chat-1'));
    await repository.saveMessage(
      id: 'message-1',
      conversationId: 'chat-1',
      role: 'user',
      content: 'First question',
      status: 'complete',
    );
    await repository.saveMessage(
      id: 'message-2',
      conversationId: 'chat-1',
      role: 'assistant',
      content: 'First answer',
      status: 'complete',
    );

    final messages = await repository.getMessages('chat-1');
    expect(
        messages.map((message) => message['id']), ['message-1', 'message-2']);
    expect(messages.map((message) => message['sequence_number']), [1, 2]);
  });

  test('replacing a message pair preserves its sequence and later turns',
      () async {
    await repository.createConversation(_conversation('chat-1'));
    for (final entry in [
      ('message-1', 'user', 'First question'),
      ('message-2', 'assistant', 'First answer'),
      ('message-3', 'user', 'Later question'),
      ('message-4', 'assistant', 'Later answer'),
    ]) {
      await repository.saveMessage(
        id: entry.$1,
        conversationId: 'chat-1',
        role: entry.$2,
        content: entry.$3,
        status: 'complete',
      );
    }

    await repository.replaceMessagePair(
      userMessageId: 'message-1',
      assistantMessageId: 'message-2',
      conversationId: 'chat-1',
      userSequenceNumber: 1,
      question: 'Edited question',
      answer: 'Revised answer',
      answerStatus: 'complete',
    );

    final messages = await repository.getMessages('chat-1');
    expect(messages.map((message) => message['content']), [
      'Edited question',
      'Revised answer',
      'Later question',
      'Later answer',
    ]);
    expect(
      messages.map((message) => message['sequence_number']),
      [1, 2, 3, 4],
    );
  });

  test('long-term history is user-scoped, excludes incognito, and refreshes',
      () async {
    await repository.createConversation(_conversation('chat-user-1'));
    final otherUserRepository = EdenAiConversationRepository(
      _MemoryUserDatabaseService(database),
      userId: 'user-2',
    );
    await otherUserRepository.createConversation(_conversation('chat-user-2'));
    await otherUserRepository.saveMessage(
      id: 'other-message',
      conversationId: 'chat-user-2',
      role: 'user',
      content: 'Other user private history',
      status: 'complete',
    );
    await database.insert('ai_conversations', {
      'id': 'incognito-chat',
      'user_id': 'user-1',
      'title': 'Incognito',
      'mode': EdenAiMode.ask.name,
      'created_at': 1,
      'updated_at': 1,
      'incognito': 1,
      'context_summary': '',
    });
    await database.insert('ai_messages', {
      'id': 'incognito-message',
      'user_id': 'user-1',
      'conversation_id': 'incognito-chat',
      'role': 'user',
      'content': 'Do not remember this',
      'status': 'complete',
      'created_at': 1,
      'sequence_number': 1,
    });

    expect((await repository.getAllUserMessages()).messages, isEmpty);
    await repository.saveMessage(
      id: 'user-message',
      conversationId: 'chat-user-1',
      role: 'user',
      content: 'Remember this question',
      status: 'complete',
    );

    final memory = await repository.getAllUserMessages();
    expect(memory.isCloudComplete, isTrue);
    expect(
      memory.messages.map((message) => message['content']),
      ['Remember this question'],
    );
  });
}

EdenConversation _conversation(
  String id, {
  bool incognito = false,
}) {
  final now = DateTime.utc(2026, 11, 20);
  return EdenConversation(
    id: id,
    title: 'Chat $id',
    mode: EdenAiMode.ask,
    createdAt: now,
    updatedAt: now,
    incognito: incognito,
    contextSummary: '',
  );
}
