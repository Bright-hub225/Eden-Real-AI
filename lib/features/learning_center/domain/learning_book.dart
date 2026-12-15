import 'learning_asset_url.dart';
import 'learning_category.dart';

class LearningBook {
  const LearningBook({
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
    required this.featured,
    this.publicationDate,
    this.updatedAt,
    this.categories = const [],
    this.keywords = const [],
    this.coverUrl,
    required this.pdfUrl,
    this.pdfFileSizeBytes,
    this.pdfSha256,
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
  final bool featured;
  final DateTime? publicationDate;
  final DateTime? updatedAt;
  final List<LearningCategory> categories;
  final List<String> keywords;
  final Uri? coverUrl;
  final Uri pdfUrl;
  final int? pdfFileSizeBytes;
  final String? pdfSha256;

  factory LearningBook.fromJson(Map<String, Object?> json) {
    final pdf = _optionalMap(json['pdf'], 'pdf');
    if (pdf == null) {
      throw const FormatException('Learning book pdf is required.');
    }

    final cover = json['cover'];
    Uri? coverUrl;
    if (cover != null) {
      final coverMap = _optionalMap(cover, 'cover');
      if (coverMap == null) {
        throw const FormatException(
            'Learning book cover must be an object or null.');
      }
      if (coverMap['url'] != null) {
        coverUrl = LearningAssetUrl.parse(coverMap['url'], field: 'cover.url');
      }
    }

    return LearningBook(
      id: _positiveInt(json['id'], 'id'),
      title: _requiredString(json['title'], 'title'),
      author: _requiredString(json['author'], 'author'),
      publisher: _optionalString(json['publisher']),
      description: _requiredString(json['description'], 'description'),
      shortDescription: _optionalString(json['short_description']),
      language: _optionalString(json['language']),
      pageCount: _optionalPositiveInt(json['page_count']),
      edition: _optionalString(json['edition']),
      version: _optionalString(json['version']),
      isbn: _optionalString(json['isbn']),
      featured: _boolean(json['featured']),
      publicationDate: _optionalDate(json['publication_date']),
      updatedAt: _optionalDate(json['updated_at']),
      categories: _categories(json['categories']),
      keywords: _strings(json['keywords']),
      coverUrl: coverUrl,
      pdfUrl: LearningAssetUrl.parse(pdf['url'], field: 'pdf.url'),
      pdfFileSizeBytes: _optionalPositiveInt(pdf['file_size_bytes']),
      pdfSha256: _optionalSha256(pdf['sha256']),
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
        'featured': featured,
        'publication_date': publicationDate?.toIso8601String(),
        'updated_at': updatedAt?.toIso8601String(),
        'categories': categories.map((category) => category.toJson()).toList(),
        'keywords': keywords,
        'cover': coverUrl == null ? null : {'url': coverUrl.toString()},
        'pdf': {
          'url': pdfUrl.toString(),
          'file_size_bytes': pdfFileSizeBytes,
          'sha256': pdfSha256,
        },
      };

  static Map<String, Object?>? _optionalMap(Object? value, String field) {
    if (value == null) return null;
    if (value is! Map) {
      throw FormatException('Learning book $field must be an object.');
    }
    return value.map((key, value) => MapEntry('$key', value));
  }

  static int _positiveInt(Object? value, String field) {
    final parsed = value is int ? value : int.tryParse('$value');
    if (parsed == null || parsed <= 0) {
      throw FormatException('Learning book $field must be a positive integer.');
    }
    return parsed;
  }

  static int? _optionalPositiveInt(Object? value) {
    if (value == null || value == '') return null;
    final parsed = value is int ? value : int.tryParse('$value');
    return parsed != null && parsed > 0 ? parsed : null;
  }

  static String _requiredString(Object? value, String field) {
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Learning book $field must be a non-empty string.');
    }
    return value.trim();
  }

  static String? _optionalString(Object? value) {
    if (value is! String) return null;
    final normalized = value.trim();
    return normalized.isEmpty ? null : normalized;
  }

  static bool _boolean(Object? value) {
    if (value == true || value == 1 || value == '1') return true;
    if (value == false || value == 0 || value == '0') return false;
    throw const FormatException('Learning book featured must be a boolean.');
  }

  static DateTime? _optionalDate(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return DateTime.tryParse(value.trim());
  }

  static List<LearningCategory> _categories(Object? value) {
    if (value is! List) return const [];
    final categories = <LearningCategory>[];
    for (final item in value) {
      try {
        final map = _optionalMap(item, 'category');
        if (map == null) continue;
        categories.add(LearningCategory.fromJson(map));
      } on FormatException {
        continue;
      }
    }
    return List.unmodifiable(categories);
  }

  static List<String> _strings(Object? value) {
    if (value is! List) return const [];
    return List.unmodifiable(value
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty));
  }

  static String? _optionalSha256(Object? value) {
    if (value is! String) return null;
    final normalized = value.trim().toLowerCase();
    return RegExp(r'^[a-f0-9]{64}$').hasMatch(normalized) ? normalized : null;
  }
}
