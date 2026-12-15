import 'package:eden_bible/app/providers/database_providers.dart';
import 'package:eden_bible/core/database/database_models.dart';
import 'package:eden_bible/core/database/eden_database_service.dart';
import 'package:eden_bible/features/bible/data/bible_repository.dart';
import 'package:eden_bible/features/bible/presentation/scripture_explorer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeBibleRepository extends BibleRepository {
  _FakeBibleRepository() : super(EdenDatabaseService());

  @override
  Future<List<BibleVerse>> loadChapter({
    required String book,
    required int chapter,
    String? translation,
  }) async =>
      const [
        BibleVerse(
          book: 'John',
          chapter: 3,
          verse: 10,
          text: 'He that believeth on the Son hath everlasting life.',
        ),
        BibleVerse(
          book: 'John',
          chapter: 3,
          verse: 16,
          text: 'For God so loved the world.',
        ),
        BibleVerse(
          book: 'John',
          chapter: 3,
          verse: 22,
          text: 'After these things came Jesus and his disciples.',
        ),
      ];
}

void main() {
  testWidgets('Scripture Explorer describes passage context accurately',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith(
            (ref) => _FakeBibleRepository(),
          ),
        ],
        child: const MaterialApp(
          home: ScriptureExplorerScreen(
            book: 'John',
            chapter: 3,
            verse: 16,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Passage context from the selected Bible text.'),
      findsOneWidget,
    );
    expect(find.text('Context and provenance for this passage'), findsNothing);
  });

  testWidgets('Prepare for Eden AI opens automatic verse theme analysis',
      (tester) async {
    Map<String, String>? aiQueryParameters;
    final router = GoRouter(
      initialLocation: '/explorer?book=John&chapter=3&verse=16&translation=KJV',
      routes: [
        GoRoute(
          path: '/explorer',
          builder: (_, state) => ScriptureExplorerScreen(
            book: state.uri.queryParameters['book']!,
            chapter: int.parse(state.uri.queryParameters['chapter']!),
            verse: int.parse(state.uri.queryParameters['verse']!),
            translation: state.uri.queryParameters['translation'],
          ),
        ),
        GoRoute(
          path: '/eden-ai',
          builder: (_, state) {
            aiQueryParameters = state.uri.queryParameters;
            return const Scaffold(body: Text('Eden AI chat'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bibleRepositoryProvider.overrideWith(
            (ref) => _FakeBibleRepository(),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Prepare for Eden AI'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prepare for Eden AI'));
    await tester.pumpAndSettle();

    expect(find.text('Eden AI chat'), findsOneWidget);
    expect(aiQueryParameters?['context'], 'John 3:16');
    expect(
      aiQueryParameters?['passageContext'],
      'John 3:10: He that believeth on the Son hath everlasting life.\n'
      'John 3:16 [selected verse]: For God so loved the world.\n'
      'John 3:22: After these things came Jesus and his disciples.',
    );
    expect(aiQueryParameters?['passageTranslation'], 'KJV');
    expect(aiQueryParameters?['autoThemeAnalysis'], 'true');
  });
}
