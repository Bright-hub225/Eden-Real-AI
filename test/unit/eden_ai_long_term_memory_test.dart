import 'package:eden_bible/features/eden_ai/domain/eden_ai_long_term_memory.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const builder = EdenAiLongTermMemoryBuilder();

  test('separates direct self-descriptions from repeated study topics', () {
    final memory = builder.build(
      messages: const [
        {'role': 'user', 'content': 'I love gardening.'},
        {'role': 'user', 'content': 'Explain the Gospel of John.'},
        {'role': 'user', 'content': 'Tell me more about the Gospel of John.'},
        {'role': 'assistant', 'content': 'You love gardening.'},
      ],
      isCloudComplete: true,
    );

    expect(memory, contains('"I love gardening'));
    expect(memory, contains('john (2)'));
    expect(memory, contains('never invent confidence percentages'));
    expect(memory, isNot(contains('You love gardening')));
  });

  test('marks incomplete history and returns no memory without user messages',
      () {
    expect(
      builder.build(messages: const [], isCloudComplete: false),
      isNull,
    );

    final memory = builder.build(
      messages: const [
        {'role': 'user', 'content': 'What is the meaning of this verse?'},
      ],
      isCloudComplete: false,
    );
    expect(memory, contains('History coverage may be incomplete'));
  });

  test('bounds long-term context content', () {
    final memory = builder.build(
      messages: [
        {'role': 'user', 'content': List.filled(5000, 'history').join(' ')},
      ],
      isCloudComplete: true,
    );
    expect(memory, isNotNull);
    expect(memory!.length, lessThanOrEqualTo(4000));
    expect(memory, isNot(contains(List.filled(5000, 'history').join(' '))));
  });
}
