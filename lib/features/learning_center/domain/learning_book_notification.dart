import 'learning_book.dart';

class LearningBookNotification {
  const LearningBookNotification({
    required this.book,
    required this.createdAt,
    required this.isRead,
  });

  final LearningBook book;
  final DateTime createdAt;
  final bool isRead;
}
