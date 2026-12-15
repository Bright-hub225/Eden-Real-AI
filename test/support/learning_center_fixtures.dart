import 'package:eden_bible/features/learning_center/data/learning_catalog_api_client.dart';
import 'package:eden_bible/features/learning_center/data/learning_catalog_repository.dart';
import 'package:eden_bible/features/learning_center/domain/downloaded_book.dart';
import 'package:eden_bible/features/learning_center/domain/learning_book.dart';
import 'package:eden_bible/features/learning_center/domain/learning_category.dart';

LearningBook learningBookFixture({
  int id = 1,
  String title = 'Introduction to Biblical Languages',
  String author = 'Eden Press',
  String description = 'A practical resource for studying Scripture.',
  String? shortDescription = 'A guide to biblical languages.',
  String? publisher = 'Eden Press',
  String? language = 'English',
  int? pageCount = 240,
  String? edition = 'First edition',
  String? version = '1.0',
  String? isbn = '9780000000000',
  bool featured = false,
  DateTime? publicationDate,
  DateTime? updatedAt,
  List<LearningCategory> categories = const [],
  List<String> keywords = const [],
  Uri? coverUrl,
  int? pdfFileSizeBytes = 1024 * 1024,
}) =>
    LearningBook(
      id: id,
      title: title,
      author: author,
      publisher: publisher,
      description: description,
      shortDescription: shortDescription,
      language: language,
      pageCount: pageCount,
      edition: edition,
      version: version,
      isbn: isbn,
      featured: featured,
      publicationDate: publicationDate,
      updatedAt: updatedAt,
      categories: categories,
      keywords: keywords,
      coverUrl: coverUrl,
      pdfUrl: Uri.parse('https://awakeningchristian.org/book-$id.pdf'),
      pdfFileSizeBytes: pdfFileSizeBytes,
      pdfSha256: null,
    );

LearningCatalogueResult learningCatalogueFixture({
  List<LearningBook> books = const [],
  List<LearningCategory> categories = const [],
  int page = 1,
  int perPage = 20,
  int? total,
  int? totalPages,
  LearningCatalogueSource source = LearningCatalogueSource.live,
  DateTime? refreshedAt,
  bool isStale = false,
  LearningCatalogException? refreshError,
}) =>
    LearningCatalogueResult(
      books: books,
      categories: categories,
      pagination: LearningPagination(
        page: page,
        perPage: perPage,
        total: total ?? books.length,
        totalPages: totalPages ?? (books.isEmpty ? 0 : 1),
      ),
      schemaVersion: '1.0',
      refreshedAt: refreshedAt ?? DateTime.utc(2026, 12, 1),
      source: source,
      isStale: isStale,
      refreshError: refreshError,
    );

DownloadedBook downloadedBookFixture({
  int id = 1,
  String title = 'Introduction to Biblical Languages',
  String author = 'Eden Press',
  String description = 'A practical resource for studying Scripture.',
  String? shortDescription = 'A guide to biblical languages.',
  String? language = 'English',
  int? pageCount = 240,
  Uri? coverUrl,
  String? localPdfPath,
  bool localFileAvailable = true,
}) =>
    DownloadedBook(
      id: id,
      title: title,
      author: author,
      description: description,
      shortDescription: shortDescription,
      language: language,
      pageCount: pageCount,
      coverUrl: coverUrl,
      localPdfPath: localPdfPath ?? r'C:\eden\books\book.pdf',
      downloadCompletedAt: DateTime.utc(2026, 12, 1),
      localFileAvailable: localFileAvailable,
    );
