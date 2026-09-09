import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/eden_ai/data/eden_ai_gateway.dart';
import '../../features/eden_ai/data/eden_ai_gateway_client.dart';
import '../../core/constants/app_config.dart';
import '../../core/database/user_database_service.dart';
import '../../features/eden_ai/data/eden_ai_conversation_repository.dart';
import '../../features/eden_ai/data/eden_ai_preferences_repository.dart';
import '../../features/eden_ai/data/bible_context_retriever.dart';
import '../../features/eden_ai/domain/ai_context_builder.dart';
import 'database_providers.dart';
import 'user_data_providers.dart';

final edenAiGatewayProvider = Provider<EdenAiGateway>((ref) {
	if (!AppConfig.hasSupabaseConfig || !AppConfig.hasEdenGatewayConfig) return UnconfiguredEdenAiGateway();
	return EdenAiGatewayClient(Supabase.instance.client);
});

final edenAiConversationRepositoryProvider = Provider<EdenAiConversationRepository>((ref) => EdenAiConversationRepository(UserDatabaseService()));

final bibleContextRetrieverProvider = Provider<BibleContextRetriever>((ref) => LocalBibleContextRetriever(ref.watch(bibleSearchRepositoryProvider)));

final aiContextBuilderProvider = Provider<AIContextBuilder>((ref) => AIContextBuilder(ref.watch(bibleContextRetrieverProvider)));
final bibleCitationResolverProvider = Provider<BibleCitationResolver>((ref) {
	final retriever = ref.watch(bibleContextRetrieverProvider);
	if (retriever is BibleCitationResolver) return retriever;
	throw StateError('Bible citation verification is unavailable.');
});
final edenAiTranslationsProvider = FutureProvider<List<String>>((ref) => ref.watch(bibleSearchRepositoryProvider).availableTranslations());
final edenAiPreferencesProvider = Provider<EdenAiPreferencesRepository>((ref) => EdenAiPreferencesRepository(ref.watch(userDatabaseServiceProvider)));
final edenAiTranslationPreferenceProvider = FutureProvider<String?>((ref) => ref.watch(edenAiPreferencesProvider).translation());
