import '../../bible/data/bible_repository.dart';
import '../../study/data/user_study_repository.dart';
import '../domain/home_dashboard.dart';

class HomeActivityService {
  HomeActivityService(this._bibleRepository, this._userStudyRepository);

  final BibleRepository _bibleRepository;
  final UserStudyRepository _userStudyRepository;

  Future<HomeDashboardData> load() async {
    final dailyVerse = await _bibleRepository.loadDailyVerse();
    final summary = await _userStudyRepository.summary();
    return HomeDashboardData(dailyVerse: dailyVerse, studySummary: summary, isOffline: true);
  }
}
