import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/eden_database_service.dart';
import '../../features/bible/data/bible_repository.dart';
import '../../features/bible/data/bible_research_repository.dart';
import '../../features/bible/data/bible_search_repository.dart';

final edenDatabaseServiceProvider =
    Provider<EdenDatabaseService>((ref) => EdenDatabaseService());

final bibleRepositoryProvider = Provider<BibleRepository>(
    (ref) => BibleRepository(ref.watch(edenDatabaseServiceProvider)));

final bibleSearchRepositoryProvider = Provider<BibleSearchRepository>(
    (ref) => BibleSearchRepository(ref.watch(edenDatabaseServiceProvider)));

final bibleResearchRepositoryProvider = Provider<BibleResearchRepository>(
  (ref) => BibleResearchRepository(
    ref.watch(edenDatabaseServiceProvider),
    ref.watch(bibleSearchRepositoryProvider),
  ),
);
