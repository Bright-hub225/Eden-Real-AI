import '../../../core/database/database_models.dart';

enum EdenAiMode { ask, study, research, compare, wordStudy, deepStudy }

class EdenAiMessage {
  const EdenAiMessage({required this.text, required this.fromUser});

  final String text;
  final bool fromUser;
}

enum EdenAiSourceType {
  scripture,
  note,
  bookmark,
  highlight,
  database,
  research,
  ai
}

class EdenAiContextItem {
  const EdenAiContextItem(
      {required this.sourceType,
      required this.label,
      required this.content,
      this.translation,
      this.verified = false,
      this.source = 'local'});

  final EdenAiSourceType sourceType;
  final String label;
  final String content;
  final String? translation;
  final bool verified;
  final String source;
}

class EdenAiCitation {
  const EdenAiCitation(
      {required this.reference,
      required this.book,
      required this.chapter,
      this.startVerse,
      this.endVerse,
      this.translation,
      required this.source,
      required this.verified});

  final String reference;
  final String book;
  final int chapter;
  final int? startVerse;
  final int? endVerse;
  final String? translation;
  final String source;
  final bool verified;

  String get displayReference =>
      translation == null ? reference : '$reference - $translation';
}

class EdenAiRequest {
  const EdenAiRequest(
      {required this.mode,
      required this.userMessage,
      this.conversationId,
      this.context = const [],
      this.previousMessages = const [],
      this.incognito = false,
      this.translation});

  final EdenAiMode mode;
  final String userMessage;
  final String? conversationId;
  final List<EdenAiContextItem> context;
  final List<EdenAiMessage> previousMessages;
  final bool incognito;
  final String? translation;

  Map<String, dynamic> toJson() => {
        if (conversationId != null) 'conversationId': conversationId,
        'mode': mode.name,
        'question': userMessage,
        'incognito': incognito,
        if (translation != null) 'translation': translation,
        'previousMessages': previousMessages
            .take(12)
            .map((item) => {
                  'role': item.fromUser ? 'user' : 'assistant',
                  'content': item.text
                })
            .toList(),
        'context': context
            .map((item) => {
                  'sourceType': item.sourceType.name,
                  'label': item.label,
                  'content': item.content,
                  'translation': item.translation,
                  'verified': item.verified,
                  'source': item.source
                })
            .toList(),
      };
}

class BibleContext {
  const BibleContext({required this.verses});

  final List<BibleVerse> verses;
}
