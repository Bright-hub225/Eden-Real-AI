import '../../study/data/user_study_repository.dart';
import 'eden_ai_models.dart';

class EdenAiStudyContextAdapter {
  const EdenAiStudyContextAdapter();

  List<EdenAiContextItem> select(List<UserStudyContextRecord> records, {required bool includeNotes, required bool includeBookmarks, required bool includeHighlights, int maxItems = 6}) {
    if (!includeNotes && !includeBookmarks && !includeHighlights) return const [];
    final selected = records.where((record) {
      return switch (record.sourceType) {
        'note' => includeNotes,
        'bookmark' => includeBookmarks,
        'highlight' => includeHighlights,
        _ => false,
      };
    });
    return [
      for (final record in selected.take(maxItems))
        EdenAiContextItem(sourceType: EdenAiSourceType.database, label: record.reference, content: record.content, source: 'your ${record.sourceType}'),
    ];
  }
}
