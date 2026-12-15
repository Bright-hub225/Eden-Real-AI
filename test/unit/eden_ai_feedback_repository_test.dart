import 'package:eden_bible/features/eden_ai/data/eden_ai_feedback_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('rejects unsupported answer feedback ratings', () async {
    final repository = SupabaseEdenAiFeedbackRepository(
      SupabaseClient('https://example.supabase.co', 'test-anon-key'),
    );

    await expectLater(
      repository.saveAnswerFeedback(
        userId: 'user-id',
        messageId: 'message-id',
        rating: 'neutral',
      ),
      throwsArgumentError,
    );
  });
}
