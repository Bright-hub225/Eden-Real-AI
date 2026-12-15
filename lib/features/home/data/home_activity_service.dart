import '../../bible/data/bible_repository.dart';
import '../../study/data/user_study_repository.dart';
import '../../../core/database/database_models.dart';
import '../domain/home_dashboard.dart';

class HomeActivityService {
  HomeActivityService(this._bibleRepository, this._userStudyRepository);

  final BibleRepository _bibleRepository;
  final UserStudyRepository _userStudyRepository;

  Future<HomeDashboardData> load() async {
    late final BibleVerse? dailyVerse;
    late final UserStudySummary summary;
    await Future.wait<void>([
      _bibleRepository.loadDailyVerse().then<void>((value) {
        dailyVerse = value;
      }),
      _userStudyRepository.summary().then<void>((value) {
        summary = value;
      }),
    ]);
    return HomeDashboardData(dailyVerse: dailyVerse, studySummary: summary, isOffline: true);
  }
}
