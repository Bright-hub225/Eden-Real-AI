import 'dart:async';

import 'package:eden_bible/core/database/user_database_service.dart';
import 'package:eden_bible/features/eden_ai/data/eden_ai_conversation_repository.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:eden_bible/features/eden_ai/presentation/eden_ai_history_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryUserDatabaseService extends UserDatabaseService {
  _MemoryUserDatabaseService(this.database);

  final Database database;

  @override
  Future<Database> open() async => database;
}

class _HistoryLauncherHost extends StatelessWidget {
  const _HistoryLauncherHost({required this.repository});

  final EdenAiConversationRepository repository;

  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => IconButton(
              tooltip: 'Open chat history',
              onPressed: () => showEdenAiHistory(
                context: context,
                repository: repository,
                onOpen: (_) {},
              ),
              icon: const Icon(Icons.history_rounded),
            ),
          ),
        ),
      );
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
    await repository.createConversation(_conversation());
  });

  tearDown(() async {
    await database.close();
  });

  testWidgets('opens chat history in a right-side panel on narrow screens',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_HistoryLauncherHost(repository: repository));
    await tester.tap(find.byTooltip('Open chat history'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final panel = find.byType(EdenAiHistorySheet);
    expect(panel, findsOneWidget);
    final panelRect = tester.getRect(panel);
    expect(panelRect.left, greaterThan(0));
    expect(panelRect.right, closeTo(360, 0.5));
    expect(panelRect.width, lessThan(360));
    await _pumpUntil(
      tester,
      () => find.text('Original chat').evaluate().isNotEmpty,
    );

    await tester.tapAt(const Offset(10, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(panel, findsNothing);
  });

  testWidgets('retains the bottom sheet presentation on tablet-width screens',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_HistoryLauncherHost(repository: repository));
    await tester.tap(find.byTooltip('Open chat history'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets('shows cached chats before the cloud history refresh completes',
      (tester) async {
    final remoteHistory = Completer<EdenAiHistorySnapshot>();
    final cachedFirstRepository = _CachedFirstRepository(
      _MemoryUserDatabaseService(database),
      cachedHistory: EdenAiHistorySnapshot(
        folders: const [],
        conversations: [_conversation()],
        syncPending: false,
      ),
      remoteHistory: remoteHistory,
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: EdenAiHistorySheet(
          repository: cachedFirstRepository,
          onOpen: (_) {},
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.text('Original chat'), findsOneWidget);
    expect(cachedFirstRepository.cloudRefreshStarted, isTrue);

    remoteHistory.complete(EdenAiHistorySnapshot(
      folders: const [],
      conversations: [_conversation(title: 'Synced chat')],
      syncPending: false,
    ));
    await tester.pump();
    await tester.pump();

    expect(find.text('Synced chat'), findsOneWidget);
    expect(find.text('Original chat'), findsNothing);
  });

  testWidgets(
      'creates, renames, moves, archives, restores, and deletes chats and folders',
      (tester) async {
    EdenConversation? openedConversation;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: EdenAiHistorySheet(
          repository: repository,
          onOpen: (conversation) => openedConversation = conversation,
        ),
      ),
    ));
    await _pumpUntil(
        tester, () => find.text('Original chat').evaluate().isNotEmpty);

    await tester.tap(find.byTooltip('Create folder'));
    await _pumpNameDialog(tester);
    await tester.enterText(find.byType(TextField), 'Study folder');
    await tester.tap(find.text('Save'));
    await _pumpUntil(
      tester,
      () =>
          find.byType(AlertDialog).evaluate().isEmpty &&
          find.text('Study folder').evaluate().isNotEmpty,
    );

    await tester.tap(find.byTooltip('Folder options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename folder'));
    await _pumpNameDialog(tester);
    await tester.enterText(find.byType(TextField), 'Renamed folder');
    await tester.tap(find.text('Save'));
    await _pumpUntil(
      tester,
      () =>
          find.byType(AlertDialog).evaluate().isEmpty &&
          find.text('Renamed folder').evaluate().isNotEmpty,
    );

    await tester.tap(find.byTooltip('Chat options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await _pumpNameDialog(tester);
    await tester.enterText(find.byType(TextField), 'Renamed chat');
    await tester.tap(find.text('Save'));
    await _pumpUntil(tester, () {
      return find.byType(AlertDialog).evaluate().isEmpty &&
          find.text('Renamed chat').evaluate().isNotEmpty;
    });

    await tester.tap(find.byTooltip('Chat options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to folder'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(SimpleDialog),
      matching: find.text('Renamed folder'),
    ));
    await _pumpUntil(
        tester, () => _chatSubtitle(tester).contains('Renamed folder'));

    await tester.tap(find.descendant(
      of: find.byType(ChoiceChip),
      matching: find.text('Renamed folder'),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Renamed chat'), findsOneWidget);

    await tester.tap(find.descendant(
      of: find.byType(ChoiceChip),
      matching: find.text('Unfiled'),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Renamed chat'), findsNothing);

    await tester.tap(find.text('Active chats'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Renamed chat'), findsOneWidget);

    await tester.tap(find.byTooltip('Chat options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from folder'));
    await _pumpUntil(
        tester, () => !_chatSubtitle(tester).contains('Renamed folder'));

    await tester.tap(find.byTooltip('Chat options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive chat'));
    await _pumpUntil(
        tester, () => find.text('Renamed chat').evaluate().isEmpty);

    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();
    expect(find.text('Renamed chat'), findsOneWidget);

    await tester.tap(find.byTooltip('Chat options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore chat'));
    await _pumpUntil(
        tester, () => find.text('Renamed chat').evaluate().isEmpty);

    await tester.tap(find.text('Active chats'));
    await tester.pumpAndSettle();
    expect(find.text('Renamed chat'), findsOneWidget);

    await tester.tap(find.text('Renamed chat'));
    expect(openedConversation?.id, 'chat-1');

    await tester.tap(find.byTooltip('Folder options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete folder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await _pumpUntil(
        tester, () => find.text('Renamed folder').evaluate().isEmpty);
    expect(find.text('Renamed chat'), findsOneWidget);

    await tester.tap(find.byTooltip('Chat options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await _pumpUntil(
        tester, () => find.text('Renamed chat').evaluate().isEmpty);
  });
}

EdenConversation _conversation({String title = 'Original chat'}) {
  final now = DateTime.utc(2026, 11, 28);
  return EdenConversation(
    id: 'chat-1',
    title: title,
    mode: EdenAiMode.ask,
    createdAt: now,
    updatedAt: now,
    incognito: false,
    contextSummary: '',
  );
}

class _CachedFirstRepository extends EdenAiConversationRepository {
  _CachedFirstRepository(
    super.databaseService, {
    required this.cachedHistory,
    required this.remoteHistory,
  }) : super(userId: 'user-1');

  final EdenAiHistorySnapshot cachedHistory;
  final Completer<EdenAiHistorySnapshot> remoteHistory;
  var cloudRefreshStarted = false;

  @override
  Future<EdenAiHistorySnapshot> loadHistory({bool syncCloud = true}) {
    if (!syncCloud) return Future.value(cachedHistory);
    cloudRefreshStarted = true;
    return remoteHistory.future;
  }
}

Future<void> _pumpNameDialog(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition,
) async {
  for (var attempt = 0; attempt < 30; attempt++) {
    if (condition()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  fail('Widget condition did not become true before the timeout.');
}

String _chatSubtitle(WidgetTester tester) {
  final tile = tester.widget<ListTile>(find.byType(ListTile).first);
  return (tile.subtitle! as Text).data!;
}
