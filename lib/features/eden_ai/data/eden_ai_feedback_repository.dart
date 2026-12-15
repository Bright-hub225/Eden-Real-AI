import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class EdenAiFeedbackRepository {
  Future<void> saveAnswerFeedback({
    required String userId,
    required String messageId,
    required String rating,
    String? conversationId,
    String? details,
  });
}

class SupabaseEdenAiFeedbackRepository implements EdenAiFeedbackRepository {
  const SupabaseEdenAiFeedbackRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<void> saveAnswerFeedback({
    required String userId,
    required String messageId,
    required String rating,
    String? conversationId,
    String? details,
  }) async {
    if (rating != 'positive' && rating != 'negative') {
      throw ArgumentError.value(
          rating, 'rating', 'Unsupported feedback rating.');
    }

    await _client.from('ai_response_feedback').upsert(
      {
        'user_id': userId,
        'message_id': messageId,
        'conversation_id': conversationId,
        'rating': rating,
        'details': details,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id,message_id',
    );
  }
}
