import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import '../domain/learning_asset_url.dart';
import '../domain/learning_book.dart';
import '../domain/learning_category.dart';

enum LearningCatalogErrorType {
  offline,
  timeout,
  badRequest,
  notFound,
  server,
  invalidResponse,
  schemaMismatch,
  network,
}

class LearningCatalogException implements Exception {
  const LearningCatalogException(
    this.type,
    this.message, {
    this.statusCode,
  });

  final LearningCatalogErrorType type;
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

enum LearningCatalogSort {
  publicationDate('publication_date'),
  title('title'),
  updated('updated');

  const LearningCatalogSort(this.apiValue);
  final String apiValue;
}

class LearningCatalogQuery {
  LearningCatalogQuery({
    this.page = 1,
    this.perPage = 20,
    this.search = '',
    this.category,
    this.featured,
    this.language,
    this.sort = LearningCatalogSort.publicationDate,
  }) {
    if (page < 1) throw ArgumentError.value(page, 'page', 'Must be positive.');
    if (perPage < 1 || perPage > 100) {
      throw ArgumentError.value(
          perPage, 'perPage', 'Must be between 1 and 100.');
    }
  }

  final int page;
  final int perPage;
  final String search;
  final String? category;
  final bool? featured;
  final String? language;
  final LearningCatalogSort sort;

  Map<String, String> toQueryParameters() => {
        'page': '$page',
        'per_page': '$perPage',
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (category != null && category!.isNotEmpty) 'category': category!,
        if (featured != null) 'featured': featured! ? 'true' : 'false',
        if (language != null && language!.trim().isNotEmpty)
          'language': language!.trim(),
        'sort': sort.apiValue,
      };

  String get cacheKey => Uri(queryParameters: toQueryParameters()).query;

  LearningCatalogQuery copyWith({
    int? page,
    int? perPage,
    String? search,
    String? category,
    bool? featured,
    String? language,
    LearningCatalogSort? sort,
    bool clearCategory = false,
    bool clearFeatured = false,
    bool clearLanguage = false,
  }) =>
      LearningCatalogQuery(
        page: page ?? this.page,
        perPage: perPage ?? this.perPage,
        search: search ?? this.search,
        category: clearCategory ? null : category ?? this.category,
        featured: clearFeatured ? null : featured ?? this.featured,
        language: clearLanguage ? null : language ?? this.language,
        sort: sort ?? this.sort,
      );
}

class LearningPagination {
  const LearningPagination({
    required this.page,
    required this.perPage,
    required this.total,
    required this.totalPages,
  });

  final int page;
  final int perPage;
  final int total;
  final int totalPages;

  factory LearningPagination.fromJson(Map<String, Object?> json) {
    return LearningPagination(
      page: _requiredInt(json['page'], 'page', minimum: 1),
      perPage: _requiredInt(json['per_page'], 'per_page', minimum: 1),
      total: _requiredInt(json['total'], 'total', minimum: 0),
      totalPages: _requiredInt(json['total_pages'], 'total_pages', minimum: 0),
    );
  }

  Map<String, Object?> toJson() => {
        'page': page,
        'per_page': perPage,
        'total': total,
        'total_pages': totalPages,
      };

  static int _requiredInt(Object? value, String field, {required int minimum}) {
    final parsed = value is int ? value : int.tryParse('$value');
    if (parsed == null || parsed < minimum) {
      throw FormatException('Pagination $field is invalid.');
    }
    return parsed;
  }
}

class LearningCatalogPage {
  LearningCatalogPage({
    required List<LearningBook> books,
    required this.pagination,
    required this.schemaVersion,
  }) : books = List.unmodifiable(books);

  final List<LearningBook> books;
  final LearningPagination pagination;
  final String schemaVersion;
}

class LearningCatalogHttpResponse {
  const LearningCatalogHttpResponse({
    required this.statusCode,
    required this.body,
    required this.finalUri,
  });

  final int statusCode;
  final String body;
  final Uri finalUri;
}

abstract interface class LearningCatalogTransport {
  Future<LearningCatalogHttpResponse> get(
    Uri uri, {
    required Duration timeout,
    required int maxRedirects,
  });

  void close();
}

class IoLearningCatalogTransport implements LearningCatalogTransport {
  IoLearningCatalogTransport({HttpClient? httpClient})
      : _httpClient = httpClient ?? HttpClient();

  final HttpClient _httpClient;

  @override
  Future<LearningCatalogHttpResponse> get(
    Uri uri, {
    required Duration timeout,
    required int maxRedirects,
  }) async {
    var currentUri = uri;
    for (var redirects = 0;; redirects++) {
      _validateEndpointUri(currentUri);
      final request = await _httpClient.getUrl(currentUri).timeout(timeout);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(timeout);
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (response.isRedirect && location != null) {
        await response.drain<void>();
        if (redirects >= maxRedirects) {
          throw const LearningCatalogException(
            LearningCatalogErrorType.network,
            'The catalogue endpoint redirected too many times.',
          );
        }
        currentUri = currentUri.resolve(location);
        _validateEndpointUri(currentUri);
        continue;
      }

      final body =
          await response.transform(utf8.decoder).join().timeout(timeout);
      return LearningCatalogHttpResponse(
        statusCode: response.statusCode,
        body: body,
        finalUri: currentUri,
      );
    }
  }

  static void _validateEndpointUri(Uri uri) {
    if (uri.scheme != 'https' ||
        !LearningAssetUrl.allowedHosts.contains(uri.host.toLowerCase()) ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443)) {
      throw const LearningCatalogException(
        LearningCatalogErrorType.network,
        'The catalogue request must use a trusted HTTPS Eden endpoint.',
      );
    }
  }

  @override
  void close() => _httpClient.close(force: true);
}

class LearningCatalogApiClient {
  LearningCatalogApiClient({
    LearningCatalogTransport? transport,
    Uri? baseUri,
    this.requestTimeout = const Duration(seconds: 15),
    this.maximumRedirects = 3,
  })  : _transport = transport ?? IoLearningCatalogTransport(),
        _baseUri = _withTrailingSlash(baseUri ?? Uri.parse(defaultBaseUrl)) {
    if (_baseUri.scheme != 'https' ||
        !LearningAssetUrl.allowedHosts.contains(_baseUri.host.toLowerCase()) ||
        _baseUri.userInfo.isNotEmpty ||
        (_baseUri.hasPort && _baseUri.port != 443)) {
      throw ArgumentError.value(
          baseUri, 'baseUri', 'Must be a trusted HTTPS Eden endpoint.');
    }
  }

  static const defaultBaseUrl =
      'https://awakeningchristian.org/wp-json/eden/v1/';

  static Uri _withTrailingSlash(Uri uri) {
    if (uri.hasQuery || uri.hasFragment) {
      throw ArgumentError.value(
          uri, 'baseUri', 'Must not contain a query or fragment.');
    }
    return uri.path.endsWith('/') ? uri : uri.replace(path: '${uri.path}/');
  }

  final LearningCatalogTransport _transport;
  final Uri _baseUri;
  final Duration requestTimeout;
  final int maximumRedirects;

  Future<LearningCatalogPage> fetchBooks(LearningCatalogQuery query) async {
    final uri = _endpoint('learning-books').replace(
      queryParameters: query.toQueryParameters(),
    );
    final payload = await _getJson(uri);
    final envelope = _envelope(payload);
    final rawBooks = envelope['books'];
    if (rawBooks is! List) {
      throw const LearningCatalogException(
        LearningCatalogErrorType.invalidResponse,
        'The catalogue response did not contain a books list.',
      );
    }
    final books = rawBooks.map((item) {
      final map = _map(item, 'book');
      try {
        return LearningBook.fromJson(map);
      } on FormatException catch (error) {
        throw LearningCatalogException(
          LearningCatalogErrorType.invalidResponse,
          error.message,
        );
      }
    }).toList(growable: false);
    final pagination = _map(envelope['pagination'], 'pagination');
    try {
      return LearningCatalogPage(
        books: books,
        pagination: LearningPagination.fromJson(pagination),
        schemaVersion: _schemaVersion(envelope),
      );
    } on FormatException catch (error) {
      throw LearningCatalogException(
        LearningCatalogErrorType.invalidResponse,
        error.message,
      );
    }
  }

  Future<LearningBook> fetchBook(int id) async {
    if (id <= 0) throw ArgumentError.value(id, 'id', 'Must be positive.');
    final payload = await _getJson(_endpoint('learning-books/$id'));
    final envelope = _envelope(payload);
    try {
      return LearningBook.fromJson(_map(envelope['book'], 'book'));
    } on FormatException catch (error) {
      throw LearningCatalogException(
        LearningCatalogErrorType.invalidResponse,
        error.message,
      );
    }
  }

  Future<List<LearningCategory>> fetchCategories() async {
    final payload = await _getJson(_endpoint('learning-categories'));
    final envelope = _envelope(payload);
    final rawCategories = envelope['categories'];
    if (rawCategories is! List) {
      throw const LearningCatalogException(
        LearningCatalogErrorType.invalidResponse,
        'The catalogue response did not contain a categories list.',
      );
    }
    final categories = <LearningCategory>[];
    for (final item in rawCategories) {
      try {
        categories.add(LearningCategory.fromJson(_map(item, 'category')));
      } on FormatException catch (error) {
        throw LearningCatalogException(
          LearningCatalogErrorType.invalidResponse,
          error.message,
        );
      }
    }
    return List.unmodifiable(categories);
  }

  Future<Map<String, Object?>> _getJson(Uri uri) async {
    late final LearningCatalogHttpResponse response;
    try {
      response = await _transport
          .get(uri, timeout: requestTimeout, maxRedirects: maximumRedirects)
          .timeout(requestTimeout);
    } on TimeoutException {
      throw const LearningCatalogException(
        LearningCatalogErrorType.timeout,
        'The Learning Center catalogue request timed out.',
      );
    } on SocketException {
      throw const LearningCatalogException(
        LearningCatalogErrorType.offline,
        'The Learning Center catalogue is unavailable without an internet connection.',
      );
    } on HttpException catch (error) {
      throw LearningCatalogException(
        LearningCatalogErrorType.network,
        'The Learning Center catalogue request failed: ${error.message}',
      );
    } on LearningCatalogException {
      rethrow;
    } catch (error, stackTrace) {
      developer.log(
        'Learning catalogue transport failed (${error.runtimeType}).',
        name: 'eden.learning_center.api',
        stackTrace: stackTrace,
      );
      throw const LearningCatalogException(
        LearningCatalogErrorType.network,
        'The Learning Center catalogue could not be reached.',
      );
    }

    if (response.finalUri.scheme != 'https' ||
        !LearningAssetUrl.allowedHosts
            .contains(response.finalUri.host.toLowerCase()) ||
        response.finalUri.userInfo.isNotEmpty ||
        (response.finalUri.hasPort && response.finalUri.port != 443)) {
      throw const LearningCatalogException(
        LearningCatalogErrorType.network,
        'The catalogue redirected to an untrusted destination.',
      );
    }
    if (response.statusCode != HttpStatus.ok) {
      final type = switch (response.statusCode) {
        HttpStatus.badRequest => LearningCatalogErrorType.badRequest,
        HttpStatus.notFound => LearningCatalogErrorType.notFound,
        >= HttpStatus.internalServerError => LearningCatalogErrorType.server,
        _ => LearningCatalogErrorType.network,
      };
      throw LearningCatalogException(
        type,
        _statusMessage(response.statusCode),
        statusCode: response.statusCode,
      );
    }

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw const FormatException(
            'The catalogue response must be a JSON object.');
      }
      return decoded.map((key, value) => MapEntry('$key', value));
    } on FormatException catch (error) {
      throw LearningCatalogException(
        LearningCatalogErrorType.invalidResponse,
        'The catalogue returned invalid JSON: ${error.message}',
        statusCode: response.statusCode,
      );
    }
  }

  Uri _endpoint(String path) => _baseUri.resolve(path);

  Map<String, Object?> _envelope(Map<String, Object?> payload) {
    if (payload['success'] != true) {
      throw const LearningCatalogException(
        LearningCatalogErrorType.invalidResponse,
        'The catalogue response did not indicate success.',
      );
    }
    final schema = payload['schema_version'];
    if (schema != '1.0') {
      throw LearningCatalogException(
        LearningCatalogErrorType.schemaMismatch,
        'Unsupported Learning Center catalogue schema version: $schema',
      );
    }
    return payload;
  }

  String _schemaVersion(Map<String, Object?> payload) =>
      payload['schema_version'] as String;

  Map<String, Object?> _map(Object? value, String field) {
    if (value is! Map) {
      throw LearningCatalogException(
        LearningCatalogErrorType.invalidResponse,
        'The catalogue $field record is malformed.',
      );
    }
    return value.map((key, value) => MapEntry('$key', value));
  }

  String _statusMessage(int statusCode) => switch (statusCode) {
        400 => 'The catalogue rejected the request parameters.',
        404 => 'The requested catalogue resource was not found.',
        >= 500 =>
          'The Learning Center catalogue server is temporarily unavailable.',
        _ => 'The Learning Center catalogue returned HTTP $statusCode.',
      };

  void close() => _transport.close();
}
