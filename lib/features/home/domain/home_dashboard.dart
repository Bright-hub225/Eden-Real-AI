import '../../../core/database/database_models.dart';
import '../../study/data/user_study_repository.dart';

class HomeDashboardData {
  const HomeDashboardData({required this.dailyVerse, required this.studySummary, required this.isOffline});

  final BibleVerse? dailyVerse;
  final UserStudySummary studySummary;
  final bool isOffline;
}

class HomeRecommendation {
  const HomeRecommendation({required this.title, required this.subtitle, required this.route, required this.reason});

  final String title;
  final String subtitle;
  final String route;
  final String reason;
}

class HomeRecommendationService {
  const HomeRecommendationService();

  HomeRecommendation nextStep(HomeDashboardData data) {
    final progress = data.studySummary.progress;
    if (progress != null) {
      return HomeRecommendation(title: 'Continue reading ${progress.book} ${progress.chapter}', subtitle: 'Pick up where you left off.', route: '/bible', reason: 'Recent reading progress');
    }
    if (data.studySummary.noteCount > 0 || data.studySummary.bookmarkCount > 0 || data.studySummary.highlightCount > 0) {
      return const HomeRecommendation(title: 'Continue your personal study', subtitle: 'Return to what you saved in Eden.', route: '/bible', reason: 'Saved study activity');
    }
    return const HomeRecommendation(title: 'Start exploring Scripture', subtitle: 'Open the offline Bible and begin your journey.', route: '/bible', reason: 'No local reading activity yet');
  }
}
