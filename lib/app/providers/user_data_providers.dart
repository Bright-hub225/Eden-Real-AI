import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database_providers.dart';
import 'authentication_providers.dart';
import '../../core/database/user_database_service.dart';
import '../../features/study/data/user_study_repository.dart';
import '../../features/home/data/home_activity_service.dart';
import '../../features/home/domain/home_dashboard.dart';
import '../../features/bible/data/bible_search_history_repository.dart';

final userDatabaseServiceProvider = Provider<UserDatabaseService>((ref) => UserDatabaseService());

final bibleSearchHistoryRepositoryProvider =
    Provider<BibleSearchHistoryDataSource>((ref) {
  final userId = ref.watch(authenticationStateProvider).user?.id;
  return BibleSearchHistoryRepository(
    ref.watch(userDatabaseServiceProvider),
    userId: userId,
  );
});

final userStudyRepositoryProvider = Provider<UserStudyRepository>((ref) {
	final userId = ref.watch(authenticationStateProvider).user?.id;
	return UserStudyRepository(ref.watch(userDatabaseServiceProvider), userId: userId);
});

final latestReadingProgressProvider = FutureProvider<ReadingProgress?>((ref) => ref.watch(userStudyRepositoryProvider).latestProgress());

final homeActivityServiceProvider = Provider<HomeActivityService>((ref) => HomeActivityService(ref.watch(bibleRepositoryProvider), ref.watch(userStudyRepositoryProvider)));

final homeDashboardProvider = FutureProvider<HomeDashboardData>((ref) => ref.watch(homeActivityServiceProvider).load());
