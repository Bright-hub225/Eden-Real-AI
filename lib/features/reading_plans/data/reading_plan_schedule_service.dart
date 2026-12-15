import '../../bible/data/bible_search_repository.dart';
import '../domain/reading_plan_models.dart';
import '../domain/reading_schedule_engine.dart';

class ReadingPlanScheduleService {
  ReadingPlanScheduleService(
    this._bibleSearchRepository, {
    ReadingScheduleEngine engine = const ReadingScheduleEngine(),
  }) : _engine = engine;

  final BibleSearchRepository _bibleSearchRepository;
  final ReadingScheduleEngine _engine;

  Future<ReadingPlanSchedule> generate({
    required ReadingPlanDuration duration,
    required ReadingArrangement arrangement,
    required DateTime startDate,
  }) async {
    return _engine.generate(
      duration: duration,
      arrangement: arrangement,
      startDate: startDate,
      canonicalChapters: await _loadCanonicalChapters(),
    );
  }

  Future<void> validate(ReadingPlanSchedule schedule) async {
    _engine.validate(schedule, await _loadCanonicalChapters());
  }

  Future<List<ReadingPlanChapter>> _loadCanonicalChapters() async {
    final catalog = await _bibleSearchRepository.loadCompleteChapterCatalog();
    final bookOrders = <String, int>{};
    return catalog.map((entry) {
      final order = bookOrders.putIfAbsent(
        entry.bookId,
        () => bookOrders.length + 1,
      );
      return ReadingPlanChapter(
        bookId: entry.bookId,
        bookOrder: order,
        bookName: entry.bookName,
        chapterNumber: entry.chapterNumber,
        verseCount: entry.verseCount,
      );
    }).toList(growable: false);
  }
}
