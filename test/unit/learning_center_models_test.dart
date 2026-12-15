import 'package:eden_bible/features/learning_center/domain/downloaded_book.dart';
import 'package:eden_bible/features/learning_center/domain/learning_book.dart';
import 'package:eden_bible/features/learning_center/domain/learning_category.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _bookJson({
  Object? cover = const {'url': 'https://awakeningchristian.org/cover.jpg'},
}) =>
    {
      'id': 42,
      'title': 'Bible Study',
      'author': 'A. Writer',
      'publisher': null,
      'description': 'A full description.',
      'short_description': null,
      'language': null,
      'page_count': null,
      'edition': null,
      'version': null,
      'isbn': null,
      'featured': false,
      'publication_date': null,
      'updated_at': null,
      'categories': [
        {'id': 5, 'name': 'Study', 'slug': 'study'},
      ],
      'keywords': ['bible'],
      'cover': cover,
      'pdf': {
        'url': 'https://awakeningchristian.org/book.pdf',
        'file_size_bytes': 1000,
        'sha256': 'a' * 64,
      },
    };

void main() {
  test('LearningBook parses required and optional catalogue metadata', () {
    final book = LearningBook.fromJson(_bookJson());

    expect(book.id, 42);
    expect(book.categories.single.name, 'Study');
    expect(book.coverUrl?.scheme, 'https');
    expect(book.publicationDate, isNull);
    expect(LearningBook.fromJson(book.toJson()).pdfUrl, book.pdfUrl);
  });

  test('LearningBook accepts null cover and missing optional metadata', () {
    final json = _bookJson(cover: null)
      ..remove('publisher')
      ..remove('short_description')
      ..remove('language')
      ..remove('page_count')
      ..remove('edition')
      ..remove('version')
      ..remove('isbn')
      ..remove('publication_date')
      ..remove('updated_at')
      ..remove('categories')
      ..remove('keywords');
    final book = LearningBook.fromJson(json);

    expect(book.coverUrl, isNull);
    expect(book.categories, isEmpty);
    expect(book.keywords, isEmpty);
    expect(book.publisher, isNull);
  });

  test('LearningBook rejects malformed required fields and unsafe URLs', () {
    expect(
      () => LearningBook.fromJson({..._bookJson(), 'title': ''}),
      throwsFormatException,
    );
    expect(
      () => LearningBook.fromJson({
        ..._bookJson(),
        'pdf': {'url': 'http://awakeningchristian.org/book.pdf'},
      }),
      throwsFormatException,
    );
  });

  test('DownloadedBook JSON roundtrip preserves offline metadata', () {
    final downloaded = DownloadedBook(
      id: 42,
      title: 'Bible Study',
      author: 'A. Writer',
      description: 'A full description.',
      categories: const [
        LearningCategory(id: 5, name: 'Study', slug: 'study'),
      ],
      localPdfPath: r'C:\documents\book.pdf',
      fileSizeBytes: 1000,
      sha256: 'b' * 64,
      downloadCompletedAt: DateTime.utc(2025, 1, 1),
      openCount: 2,
    );

    final restored = DownloadedBook.fromJson(downloaded.toJson());
    expect(restored.id, downloaded.id);
    expect(restored.localPdfPath, downloaded.localPdfPath);
    expect(restored.categories.single.slug, 'study');
    expect(restored.openCount, 2);
    expect(restored.localFileAvailable, isTrue);
  });

  test('DownloadedBook rejects malformed required fields', () {
    expect(
      () => DownloadedBook.fromJson({
        'id': 1,
        'title': 'Book',
        'author': 'Writer',
        'local_pdf_path': '',
        'download_completed_at': 'invalid',
      }),
      throwsFormatException,
    );
  });
}
