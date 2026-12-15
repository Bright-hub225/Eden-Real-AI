import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:eden_bible/features/learning_center/data/learning_catalog_api_client.dart';
import 'package:flutter_test/flutter_test.dart';

const _book = {
  'id': 42,
  'title': 'Bible Study',
  'author': 'A. Writer',
  'publisher': null,
  'description': 'A full description.',
  'short_description': null,
  'language': 'English',
  'page_count': 100,
  'edition': null,
  'version': null,
  'isbn': null,
  'featured': true,
  'publication_date': null,
  'updated_at': null,
  'categories': [],
  'keywords': [],
  'cover': null,
  'pdf': {
    'url': 'https://awakeningchristian.org/book.pdf',
    'file_size_bytes': 1000,
    'sha256': null,
  },
};

class _FakeTransport implements LearningCatalogTransport {
  _FakeTransport(this.response);

  final Future<LearningCatalogHttpResponse> Function(Uri uri) response;
  final requested = <Uri>[];
  bool closed = false;

  @override
  Future<LearningCatalogHttpResponse> get(
    Uri uri, {
    required Duration timeout,
    required int maxRedirects,
  }) {
    requested.add(uri);
    return response(uri);
  }

  @override
  void close() => closed = true;
}

LearningCatalogHttpResponse _jsonResponse(
  String body, {
  int status = HttpStatus.ok,
  Uri? uri,
}) =>
    LearningCatalogHttpResponse(
      statusCode: status,
      body: body,
      finalUri: uri ?? Uri.parse(LearningCatalogApiClient.defaultBaseUrl),
    );

String _envelope(Map<String, Object?> values, {String schema = '1.0'}) =>
    jsonEncode({'success': true, 'schema_version': schema, ...values});

void main() {
  test('catalogue request parses books and applies supported query parameters',
      () async {
    final transport = _FakeTransport(
      (_) async => _jsonResponse(
        _envelope({
          'books': [_book],
          'pagination': {
            'page': 2,
            'per_page': 5,
            'total': 11,
            'total_pages': 3,
          },
        }),
      ),
    );
    final client = LearningCatalogApiClient(transport: transport);
    final query = LearningCatalogQuery(
      page: 2,
      perPage: 5,
      search: 'languages',
      category: 'hebrew',
      featured: true,
      language: 'English',
      sort: LearningCatalogSort.title,
    );

    final page = await client.fetchBooks(query);

    expect(page.books.single.title, 'Bible Study');
    expect(page.pagination.totalPages, 3);
    expect(transport.requested.single.queryParameters, {
      'page': '2',
      'per_page': '5',
      'search': 'languages',
      'category': 'hebrew',
      'featured': 'true',
      'language': 'English',
      'sort': 'title',
    });
  });

  test('book, category, and empty catalogue endpoints are parsed', () async {
    final transport = _FakeTransport((uri) async {
      if (uri.path.endsWith('/learning-categories')) {
        return _jsonResponse(
          _envelope({
            'categories': [
              {'id': 2, 'name': 'Greek', 'slug': 'greek'},
            ],
          }),
        );
      }
      if (uri.path.endsWith('/42')) {
        return _jsonResponse(_envelope({'book': _book}));
      }
      return _jsonResponse(
        _envelope({
          'books': <Object>[],
          'pagination': {
            'page': 1,
            'per_page': 20,
            'total': 0,
            'total_pages': 0,
          },
        }),
      );
    });
    final client = LearningCatalogApiClient(transport: transport);

    expect((await client.fetchBooks(LearningCatalogQuery())).books, isEmpty);
    expect((await client.fetchBook(42)).id, 42);
    expect((await client.fetchCategories()).single.slug, 'greek');
  });

  test('invalid JSON and unexpected schema produce typed errors', () async {
    final invalid = LearningCatalogApiClient(
      transport: _FakeTransport((_) async => _jsonResponse('{')),
    );
    await expectLater(
      invalid.fetchCategories(),
      throwsA(
        isA<LearningCatalogException>().having(
          (error) => error.type,
          'type',
          LearningCatalogErrorType.invalidResponse,
        ),
      ),
    );

    final version = LearningCatalogApiClient(
      transport: _FakeTransport(
        (_) async => _jsonResponse(_envelope({}, schema: '2.0')),
      ),
    );
    await expectLater(
      version.fetchCategories(),
      throwsA(
        isA<LearningCatalogException>().having(
          (error) => error.type,
          'type',
          LearningCatalogErrorType.schemaMismatch,
        ),
      ),
    );
  });

  test('HTTP and network errors are distinguished', () async {
    final notFound = LearningCatalogApiClient(
      transport: _FakeTransport(
        (_) async => _jsonResponse('', status: HttpStatus.notFound),
      ),
    );
    await expectLater(
      notFound.fetchCategories(),
      throwsA(
        isA<LearningCatalogException>().having(
          (error) => error.type,
          'type',
          LearningCatalogErrorType.notFound,
        ),
      ),
    );

    final offline = LearningCatalogApiClient(
      transport:
          _FakeTransport((_) async => throw const SocketException('offline')),
    );
    await expectLater(
      offline.fetchCategories(),
      throwsA(
        isA<LearningCatalogException>().having(
          (error) => error.type,
          'type',
          LearningCatalogErrorType.offline,
        ),
      ),
    );

    for (final (status, errorType) in [
      (HttpStatus.badRequest, LearningCatalogErrorType.badRequest),
      (HttpStatus.internalServerError, LearningCatalogErrorType.server),
    ]) {
      final client = LearningCatalogApiClient(
        transport: _FakeTransport(
          (_) async => _jsonResponse('', status: status),
        ),
      );
      await expectLater(
        client.fetchCategories(),
        throwsA(
          isA<LearningCatalogException>().having(
            (error) => error.type,
            'type',
            errorType,
          ),
        ),
      );
    }
  });

  test('untrusted final URL is rejected', () async {
    final client = LearningCatalogApiClient(
      transport: _FakeTransport(
        (_) async => _jsonResponse(
          '{"success":true,"schema_version":"1.0","categories":[]}',
          uri: Uri.parse(
              'https://example.com/wp-json/eden/v1/learning-categories'),
        ),
      ),
    );
    await expectLater(
      client.fetchCategories(),
      throwsA(isA<LearningCatalogException>()),
    );
  });

  test('request timeout and invalid pagination parameters are explicit',
      () async {
    final client = LearningCatalogApiClient(
      transport: _FakeTransport(
          (_) => Completer<LearningCatalogHttpResponse>().future),
      requestTimeout: const Duration(milliseconds: 5),
    );
    await expectLater(
      client.fetchCategories(),
      throwsA(
        isA<LearningCatalogException>().having(
          (error) => error.type,
          'type',
          LearningCatalogErrorType.timeout,
        ),
      ),
    );
    expect(() => LearningCatalogQuery(perPage: 101), throwsArgumentError);
  });
}
