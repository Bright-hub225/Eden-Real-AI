import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/eden_ai/data/eden_ai_gateway.dart';
import '../../features/eden_ai/data/eden_ai_gateway_client.dart';
import '../../core/constants/app_config.dart';
import '../../features/eden_ai/data/eden_ai_conversation_repository.dart';
import '../../features/eden_ai/data/eden_ai_feedback_repository.dart';
import '../../features/eden_ai/data/eden_ai_preferences_repository.dart';
import '../../features/eden_ai/data/bible_context_retriever.dart';
import '../../features/eden_ai/domain/ai_context_builder.dart';
import 'authentication_providers.dart';
import 'database_providers.dart';
import 'user_data_providers.dart';

final edenAiGatewayProvider = Provider<EdenAiGateway>((ref) {
  if (!AppConfig.hasSupabaseConfig || !AppConfig.hasEdenGatewayConfig) {
    return UnconfiguredEdenAiGateway();
  }
  return EdenAiGatewayClient(Supabase.instance.client);
});

final edenAiConversationRepositoryProvider =
    Provider<EdenAiConversationRepository>((ref) {
  final userId = ref.watch(authenticationStateProvider).user?.id;
  return EdenAiConversationRepository(
    ref.watch(userDatabaseServiceProvider),
    userId: userId ?? '',
    cloudClient: AppConfig.hasSupabaseConfig ? Supabase.instance.client : null,
  );
});

final edenAiFeedbackRepositoryProvider =
    Provider<EdenAiFeedbackRepository>((ref) {
  if (!AppConfig.hasSupabaseConfig) {
    throw StateError('Eden AI feedback requires configured authentication.');
  }
  return SupabaseEdenAiFeedbackRepository(Supabase.instance.client);
});

final bibleContextRetrieverProvider = Provider<LocalBibleContextRetriever>(
    (ref) =>
        LocalBibleContextRetriever(ref.watch(bibleSearchRepositoryProvider)));

final aiContextBuilderProvider =
    Provider<AIContextBuilder>((ref) => AIContextBuilder(
          ref.watch(bibleContextRetrieverProvider),
          researchDataSource: ref.watch(bibleResearchRepositoryProvider),
        ));
final bibleCitationResolverProvider = Provider<BibleCitationResolver>(
    (ref) => ref.watch(bibleContextRetrieverProvider));
final edenAiTranslationsProvider = FutureProvider<List<String>>(
    (ref) => ref.watch(bibleSearchRepositoryProvider).availableTranslations());
final edenAiPreferencesProvider = Provider<EdenAiPreferencesRepository>((ref) =>
    EdenAiPreferencesRepository(ref.watch(userDatabaseServiceProvider)));
final edenAiTranslationPreferenceProvider = FutureProvider<String?>(
    (ref) => ref.watch(edenAiPreferencesProvider).translation());
