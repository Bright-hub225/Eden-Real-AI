import 'learning_book.dart';
import 'learning_category.dart';
import 'learning_asset_url.dart';

class DownloadedBook {
  const DownloadedBook({
    required this.id,
    required this.title,
    required this.author,
    this.publisher,
    required this.description,
    this.shortDescription,
    this.language,
    this.pageCount,
    this.edition,
    this.version,
    this.isbn,
    this.categories = const [],
    this.keywords = const [],
    this.coverUrl,
    required this.localPdfPath,
    this.fileSizeBytes,
    this.sha256,
    required this.downloadCompletedAt,
    this.lastOpenedAt,
    this.openCount = 0,
    this.publicationDate,
    this.updatedAt,
    this.localFileAvailable = true,
  });

  final int id;
  final String title;
  final String author;
  final String? publisher;
  final String description;
  final String? shortDescription;
  final String? language;
  final int? pageCount;
  final String? edition;
  final String? version;
  final String? isbn;
  final List<LearningCategory> categories;
  final List<String> keywords;
  final Uri? coverUrl;
  final String localPdfPath;
  final int? fileSizeBytes;
  final String? sha256;
  final DateTime downloadCompletedAt;
  final DateTime? lastOpenedAt;
  final int openCount;
  final DateTime? publicationDate;
  final DateTime? updatedAt;
  final bool localFileAvailable;

  factory DownloadedBook.fromLearningBook({
    required LearningBook book,
    required String localPdfPath,
    required DateTime downloadCompletedAt,
    required int fileSizeBytes,
    required String sha256,
  }) {
    return DownloadedBook(
      id: book.id,
      title: book.title,
      author: book.author,
      publisher: book.publisher,
      description: book.description,
      shortDescription: book.shortDescription,
      language: book.language,
      pageCount: book.pageCount,
      edition: book.edition,
      version: book.version,
      isbn: book.isbn,
      categories: book.categories,
      keywords: book.keywords,
      coverUrl: book.coverUrl,
      localPdfPath: localPdfPath,
      fileSizeBytes: fileSizeBytes,
      sha256: sha256,
      downloadCompletedAt: downloadCompletedAt,
      publicationDate: book.publicationDate,
      updatedAt: book.updatedAt,
    );
  }

  factory DownloadedBook.fromJson(Map<String, Object?> json) {
    final categoriesValue = json['categories'];
    final categories = <LearningCategory>[];
    if (categoriesValue is List) {
      for (final item in categoriesValue) {
        if (item is Map) {
          try {
            categories.add(LearningCategory.fromJson(
              item.map((key, value) => MapEntry('$key', value)),
            ));
          } on FormatException {
            continue;
          }
        }
      }
    }

    final coverValue = json['cover_url'];
    final coverUrl = coverValue == null
        ? null
        : LearningAssetUrl.parse(coverValue, field: 'cover_url');
    final downloaded =
        DateTime.tryParse('${json['download_completed_at'] ?? ''}');
    if (downloaded == null) {
      throw const FormatException('Downloaded book download date is invalid.');
    }

    return DownloadedBook(
      id: _positiveInt(json['id'], 'id'),
      title: _requiredString(json['title'], 'title'),
      author: _requiredString(json['author'], 'author'),
      publisher: _optionalString(json['publisher']),
      description: _optionalString(json['description']) ?? '',
      shortDescription: _optionalString(json['short_description']),
      language: _optionalString(json['language']),
      pageCount: _optionalInt(json['page_count']),
      edition: _optionalString(json['edition']),
      version: _optionalString(json['version']),
      isbn: _optionalString(json['isbn']),
      categories: List.unmodifiable(categories),
      keywords: _stringList(json['keywords']),
      coverUrl: coverUrl,
      localPdfPath: _requiredString(json['local_pdf_path'], 'local_pdf_path'),
      fileSizeBytes: _optionalInt(json['file_size_bytes']),
      sha256: _optionalSha256(json['sha256']),
      downloadCompletedAt: downloaded,
      lastOpenedAt: _optionalDate(json['last_opened_at']),
      openCount: _optionalInt(json['open_count']) ?? 0,
      publicationDate: _optionalDate(json['publication_date']),
      updatedAt: _optionalDate(json['updated_at']),
      localFileAvailable: json['local_file_available'] != false,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'publisher': publisher,
        'description': description,
        'short_description': shortDescription,
        'language': language,
        'page_count': pageCount,
        'edition': edition,
        'version': version,
        'isbn': isbn,
        'categories': categories.map((item) => item.toJson()).toList(),
        'keywords': keywords,
        'cover_url': coverUrl?.toString(),
        'local_pdf_path': localPdfPath,
        'file_size_bytes': fileSizeBytes,
        'sha256': sha256,
        'download_completed_at': downloadCompletedAt.toIso8601String(),
        'last_opened_at': lastOpenedAt?.toIso8601String(),
        'open_count': openCount,
        'publication_date': publicationDate?.toIso8601String(),
        'updated_at': updatedAt?.toIso8601String(),
        'local_file_available': localFileAvailable,
      };

  DownloadedBook copyWith({
    String? localPdfPath,
    DateTime? lastOpenedAt,
    int? openCount,
    bool? localFileAvailable,
  }) =>
      DownloadedBook(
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
        categories: categories,
        keywords: keywords,
        coverUrl: coverUrl,
        localPdfPath: localPdfPath ?? this.localPdfPath,
        fileSizeBytes: fileSizeBytes,
        sha256: sha256,
        downloadCompletedAt: downloadCompletedAt,
        lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
        openCount: openCount ?? this.openCount,
        publicationDate: publicationDate,
        updatedAt: updatedAt,
        localFileAvailable: localFileAvailable ?? this.localFileAvailable,
      );

  static int _positiveInt(Object? value, String field) {
    final parsed = value is int ? value : int.tryParse('$value');
    if (parsed == null || parsed <= 0) {
      throw FormatException(
          'Downloaded book $field must be a positive integer.');
    }
    return parsed;
  }

  static int? _optionalInt(Object? value) {
    if (value == null || value == '') return null;
    final parsed = value is int ? value : int.tryParse('$value');
    return parsed != null && parsed >= 0 ? parsed : null;
  }

  static String _requiredString(Object? value, String field) {
    if (value is! String || value.trim().isEmpty) {
      throw FormatException(
          'Downloaded book $field must be a non-empty string.');
    }
    return value.trim();
  }

  static String? _optionalString(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return value.trim();
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return List.unmodifiable(value
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty));
  }

  static DateTime? _optionalDate(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  static String? _optionalSha256(Object? value) {
    if (value is! String) return null;
    final normalized = value.trim().toLowerCase();
    return RegExp(r'^[a-f0-9]{64}$').hasMatch(normalized) ? normalized : null;
  }
}
