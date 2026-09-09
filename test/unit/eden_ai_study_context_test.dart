import 'package:eden_bible/features/eden_ai/domain/eden_ai_study_context.dart';
import 'package:eden_bible/features/study/data/user_study_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const records = [
    UserStudyContextRecord(sourceType: 'note', reference: 'John 3:16', content: 'My note'),
    UserStudyContextRecord(sourceType: 'bookmark', reference: 'Romans 5:8', content: 'Bookmarked Scripture'),
    UserStudyContextRecord(sourceType: 'highlight', reference: 'Psalm 23:1', content: 'Highlighted Scripture'),
  ];

  test('disabled study sources never become context', () {
    final result = const EdenAiStudyContextAdapter().select(records, includeNotes: false, includeBookmarks: false, includeHighlights: false);

    expect(result, isEmpty);
  });

  test('enabled study sources are selected and bounded', () {
    final result = const EdenAiStudyContextAdapter().select(records, includeNotes: true, includeBookmarks: false, includeHighlights: true, maxItems: 1);

    expect(result, hasLength(1));
    expect(result.single.source, 'your note');
  });

  test('source selection excludes disabled types', () {
    final result = const EdenAiStudyContextAdapter().select(records, includeNotes: false, includeBookmarks: true, includeHighlights: false);

    expect(result.single.label, 'Romans 5:8');
  });
}