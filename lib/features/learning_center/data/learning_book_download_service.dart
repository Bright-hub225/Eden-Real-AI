import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import '../domain/learning_asset_url.dart';
import '../domain/learning_book.dart';
import 'learning_center_storage.dart';

enum LearningPdfDownloadErrorType {
  invalidUrl,
  unsafeRedirect,
  tooManyRedirects,
  http,
  timeout,
  network,
  cancelled,
  duplicate,
  tooLarge,
  invalidPdf,
  sizeMismatch,
  checksumMismatch,
  insufficientStorage,
  storage,
}

class LearningPdfDownloadException implements Exception {
  const LearningPdfDownloadException(this.type, this.message);

  final LearningPdfDownloadErrorType type;
  final String message;

  @override
  String toString() => message;
}

enum LearningDownloadCancellationReason { user, timeout }

class LearningDownloadCancellation {
  bool _isCancelled = false;
  LearningDownloadCancellationReason? _reason;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _isCancelled;
  LearningDownloadCancellationReason? get reason => _reason;

  void onCancel(void Function() listener) {
    if (_isCancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void cancel({
    LearningDownloadCancellationReason reason =
        LearningDownloadCancellationReason.user,
  }) {
    if (_isCancelled) return;
    _isCancelled = true;
    _reason = reason;
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }
}

class LearningPdfDownloadProgress {
  const LearningPdfDownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
  });

  final int receivedBytes;
  final int? totalBytes;

  double? get fraction {
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    return math.min(1, receivedBytes / total);
  }
}

class LearningPdfDownloadResult {
  const LearningPdfDownloadResult({
    required this.localPath,
    required this.fileSizeBytes,
    required this.sha256,
    required this.alreadyPresent,
  });

  final String localPath;
  final int fileSizeBytes;
  final String sha256;
  final bool alreadyPresent;
}

class LearningPdfDownloadResponse {
  const LearningPdfDownloadResponse({
    required this.statusCode,
    required this.finalUri,
    required this.body,
    this.contentLength,
    this.location,
  });

  final int statusCode;
  final Uri finalUri;
  final Stream<List<int>> body;
  final int? contentLength;
  final String? location;
}

abstract interface class LearningPdfTransport {
  Future<LearningPdfDownloadResponse> get(
    Uri uri, {
    required Duration timeout,
    required LearningDownloadCancellation cancellation,
  });

  void close();
}

class IoLearningPdfTransport implements LearningPdfTransport {
  IoLearningPdfTransport({HttpClient? client})
      : _client = client ?? HttpClient();

  final HttpClient _client;

  @override
  Future<LearningPdfDownloadResponse> get(
    Uri uri, {
    required Duration timeout,
    required LearningDownloadCancellation cancellation,
  }) async {
    final request = await _client.getUrl(uri).timeout(timeout);
    request.followRedirects = false;
    request.headers
      ..set(HttpHeaders.acceptHeader, 'application/pdf')
      ..set(HttpHeaders.acceptEncodingHeader, 'identity');
    cancellation.onCancel(() {
      request.abort(const HttpException('Learning Center download cancelled.'));
      _client.close(force: true);
    });

    final response = await request.close().timeout(timeout);
    return LearningPdfDownloadResponse(
      statusCode: response.statusCode,
      finalUri: uri,
      body: response,
      contentLength: response.contentLength < 0 ? null : response.contentLength,
      location: response.headers.value(HttpHeaders.locationHeader),
    );
  }

  @override
  void close() => _client.close(force: true);
}

typedef LearningPdfProgressCallback = void Function(
  LearningPdfDownloadProgress progress,
);

class LearningBookDownloadService {
  LearningBookDownloadService({
    required LearningCenterStorage storage,
    LearningPdfTransport Function()? transportFactory,
    this.maximumFileSizeBytes = 100 * 1024 * 1024,
    this.requestTimeout = const Duration(seconds: 20),
    this.inactivityTimeout = const Duration(seconds: 30),
    this.overallTimeout = const Duration(minutes: 10),
    this.maximumRedirects = 3,
  })  : _storage = storage,
        _transportFactory = transportFactory ?? IoLearningPdfTransport.new {
    if (maximumFileSizeBytes <= 0) {
      throw ArgumentError.value(
        maximumFileSizeBytes,
        'maximumFileSizeBytes',
        'Must be positive.',
      );
    }
    if (maximumRedirects < 0) {
      throw ArgumentError.value(
        maximumRedirects,
        'maximumRedirects',
        'Must not be negative.',
      );
    }
  }

  final LearningCenterStorage _storage;
  final LearningPdfTransport Function() _transportFactory;
  final int maximumFileSizeBytes;
  final Duration requestTimeout;
  final Duration inactivityTimeout;
  final Duration overallTimeout;
  final int maximumRedirects;
  final Map<int, LearningDownloadCancellation> _activeDownloads = {};
  Future<void>? _partialCleanup;

  Future<LearningPdfDownloadResult> download(
    LearningBook book, {
    LearningPdfProgressCallback? onProgress,
  }) {
    if (_activeDownloads.containsKey(book.id)) {
      return Future.error(
        const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.duplicate,
          'This book is already being downloaded.',
        ),
      );
    }

    final cancellation = LearningDownloadCancellation();
    _activeDownloads[book.id] = cancellation;
    return _download(book, cancellation, onProgress).whenComplete(() {
      if (identical(_activeDownloads[book.id], cancellation)) {
        _activeDownloads.remove(book.id);
      }
    });
  }

  bool cancel(int bookId) {
    final cancellation = _activeDownloads[bookId];
    if (cancellation == null) return false;
    cancellation.cancel();
    return true;
  }

  void cancelAll() {
    for (final cancellation in _activeDownloads.values.toList()) {
      cancellation.cancel();
    }
  }

  Future<LearningPdfDownloadResult> _download(
    LearningBook book,
    LearningDownloadCancellation cancellation,
    LearningPdfProgressCallback? onProgress,
  ) async {
    final timer = Timer(
      overallTimeout,
      () => cancellation.cancel(
        reason: LearningDownloadCancellationReason.timeout,
      ),
    );
    LearningPdfTransport? transport;
    String? temporaryPath;
    var finalized = false;
    try {
      await _ensurePartialFilesCleaned();
      _throwIfCancelled(cancellation);
      _validatePdfUrl(book.pdfUrl);
      final expectedSize = book.pdfFileSizeBytes;
      if (expectedSize != null && expectedSize > maximumFileSizeBytes) {
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.tooLarge,
          'This PDF exceeds the Learning Center download size limit.',
        );
      }

      final destinationPath = await _storage.resolveBookPath(
        bookId: book.id,
        suggestedFilename: 'learning_book',
      );
      final destinationType = await FileSystemEntity.type(
        destinationPath,
        followLinks: false,
      );
      if (destinationType == FileSystemEntityType.link) {
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.storage,
          'The existing book file is not a regular local file.',
        );
      }
      var replaceInvalidExistingFile = false;
      if (destinationType == FileSystemEntityType.file) {
        final existing = await _inspectFile(
          destinationPath,
          expectedSize: expectedSize,
          expectedSha256: book.pdfSha256,
        );
        if (existing != null) {
          _throwIfCancelled(cancellation);
          onProgress?.call(
            LearningPdfDownloadProgress(
              receivedBytes: existing.fileSizeBytes,
              totalBytes: existing.fileSizeBytes,
            ),
          );
          return LearningPdfDownloadResult(
            localPath: destinationPath,
            fileSizeBytes: existing.fileSizeBytes,
            sha256: existing.sha256,
            alreadyPresent: true,
          );
        }
        replaceInvalidExistingFile = true;
      } else if (destinationType != FileSystemEntityType.notFound) {
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.storage,
          'The saved book path is not a regular file.',
        );
      }

      temporaryPath = await _storage.resolveTemporaryBookPath(destinationPath);
      await _storage.deleteFileIfExists(temporaryPath);
      _throwIfCancelled(cancellation);
      transport = _transportFactory();
      var uri = book.pdfUrl;
      late LearningPdfDownloadResponse response;
      for (var redirects = 0;; redirects++) {
        _throwIfCancelled(cancellation);
        _validatePdfUrl(uri);
        response = await transport
            .get(
              uri,
              timeout: requestTimeout,
              cancellation: cancellation,
            )
            .timeout(requestTimeout);
        _throwIfCancelled(cancellation);
        if (!_sameUri(response.finalUri, uri)) {
          throw const LearningPdfDownloadException(
            LearningPdfDownloadErrorType.unsafeRedirect,
            'The PDF server redirected without a verifiable destination.',
          );
        }
        if (!_isRedirect(response.statusCode)) break;
        await _discardResponseBody(response.body, cancellation);
        final location = response.location;
        if (location == null || location.trim().isEmpty) {
          throw const LearningPdfDownloadException(
            LearningPdfDownloadErrorType.unsafeRedirect,
            'The PDF server returned an invalid redirect.',
          );
        }
        if (redirects >= maximumRedirects) {
          throw const LearningPdfDownloadException(
            LearningPdfDownloadErrorType.tooManyRedirects,
            'The PDF server redirected too many times.',
          );
        }
        uri = uri.resolve(location);
        _validatePdfUrl(uri, isRedirect: true);
      }

      if (response.statusCode != HttpStatus.ok) {
        await _discardResponseBody(response.body, cancellation);
        throw LearningPdfDownloadException(
          LearningPdfDownloadErrorType.http,
          _httpErrorMessage(response.statusCode),
        );
      }

      final contentLength = response.contentLength;
      if (contentLength != null && contentLength > maximumFileSizeBytes) {
        await _discardResponseBody(response.body, cancellation);
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.tooLarge,
          'This PDF exceeds the Learning Center download size limit.',
        );
      }
      if (expectedSize != null &&
          contentLength != null &&
          contentLength != expectedSize) {
        await _discardResponseBody(response.body, cancellation);
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.sizeMismatch,
          'The PDF size does not match the catalogue metadata.',
        );
      }

      onProgress?.call(
        LearningPdfDownloadProgress(
          receivedBytes: 0,
          totalBytes: contentLength ?? expectedSize,
        ),
      );
      final receivedBytes = await _writeResponse(
        response.body,
        temporaryPath,
        expectedSize: expectedSize,
        contentLength: contentLength,
        cancellation: cancellation,
        onProgress: onProgress,
      );
      _throwIfCancelled(cancellation);
      if (contentLength != null && receivedBytes != contentLength) {
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.sizeMismatch,
          'The PDF download was incomplete.',
        );
      }
      if (expectedSize != null && receivedBytes != expectedSize) {
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.sizeMismatch,
          'The downloaded PDF size does not match the catalogue metadata.',
        );
      }
      final temporaryFile = File(temporaryPath);
      final signature = await _hasPdfSignature(temporaryFile);
      if (!signature) {
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.invalidPdf,
          'The downloaded file is not a valid PDF.',
        );
      }
      final digest = await _storage.sha256(temporaryPath);
      final expectedSha256 = book.pdfSha256;
      if (expectedSha256 != null &&
          digest.toLowerCase() != expectedSha256.toLowerCase()) {
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.checksumMismatch,
          'The downloaded PDF failed its SHA-256 integrity check.',
        );
      }

      _throwIfCancelled(cancellation);
      await _storage.finalizeTemporaryFile(
        temporaryPath,
        destinationPath,
        replaceExisting: replaceInvalidExistingFile,
      );
      finalized = true;
      onProgress?.call(
        LearningPdfDownloadProgress(
          receivedBytes: receivedBytes,
          totalBytes: contentLength ?? expectedSize ?? receivedBytes,
        ),
      );
      return LearningPdfDownloadResult(
        localPath: destinationPath,
        fileSizeBytes: receivedBytes,
        sha256: digest,
        alreadyPresent: false,
      );
    } on LearningPdfDownloadException {
      rethrow;
    } on TimeoutException {
      if (cancellation.reason == LearningDownloadCancellationReason.user) {
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.cancelled,
          'The PDF download was cancelled.',
        );
      }
      throw const LearningPdfDownloadException(
        LearningPdfDownloadErrorType.timeout,
        'The PDF download timed out. Check your connection and try again.',
      );
    } on SocketException {
      _throwCancellationOrNetworkError(cancellation);
    } on HttpException {
      _throwCancellationOrNetworkError(cancellation);
    } on FileSystemException catch (error) {
      if (_isInsufficientStorage(error)) {
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.insufficientStorage,
          'There is not enough device storage to save this PDF.',
        );
      }
      throw LearningPdfDownloadException(
        LearningPdfDownloadErrorType.storage,
        'The PDF could not be saved on this device: ${error.message}',
      );
    } finally {
      timer.cancel();
      transport?.close();
      if (!finalized && temporaryPath != null) {
        await _storage.deleteFileIfExists(temporaryPath);
      }
    }
  }

  Future<int> _writeResponse(
    Stream<List<int>> response,
    String temporaryPath, {
    required int? expectedSize,
    required int? contentLength,
    required LearningDownloadCancellation cancellation,
    required LearningPdfProgressCallback? onProgress,
  }) async {
    final file = File(temporaryPath);
    final handle = await file.open(mode: FileMode.write);
    final iterator = StreamIterator<List<int>>(
      response.timeout(inactivityTimeout),
    );
    var receivedBytes = 0;
    final signatureBytes = <int>[];
    final totalBytes = contentLength ?? expectedSize;
    cancellation.onCancel(() => unawaited(iterator.cancel()));
    try {
      while (await iterator.moveNext()) {
        _throwIfCancelled(cancellation);
        final chunk = iterator.current;
        receivedBytes += chunk.length;
        if (receivedBytes > maximumFileSizeBytes) {
          throw const LearningPdfDownloadException(
            LearningPdfDownloadErrorType.tooLarge,
            'This PDF exceeds the Learning Center download size limit.',
          );
        }
        if (expectedSize != null && receivedBytes > expectedSize) {
          throw const LearningPdfDownloadException(
            LearningPdfDownloadErrorType.sizeMismatch,
            'The downloaded PDF is larger than the catalogue metadata.',
          );
        }
        if (signatureBytes.length < 1024) {
          signatureBytes.addAll(
            chunk.take(1024 - signatureBytes.length),
          );
        }
        await handle.writeFrom(chunk);
        onProgress?.call(
          LearningPdfDownloadProgress(
            receivedBytes: receivedBytes,
            totalBytes: totalBytes,
          ),
        );
      }
      _throwIfCancelled(cancellation);
      if (!_containsPdfSignature(signatureBytes)) {
        throw const LearningPdfDownloadException(
          LearningPdfDownloadErrorType.invalidPdf,
          'The downloaded file is not a valid PDF.',
        );
      }
      await handle.flush();
      return receivedBytes;
    } finally {
      await iterator.cancel();
      await handle.close();
    }
  }

  Future<void> _discardResponseBody(
    Stream<List<int>> body,
    LearningDownloadCancellation cancellation,
  ) async {
    const maximumDiscardBytes = 16 * 1024;
    final iterator = StreamIterator<List<int>>(body.timeout(inactivityTimeout));
    var discardedBytes = 0;
    cancellation.onCancel(() => unawaited(iterator.cancel()));
    try {
      while (
          discardedBytes < maximumDiscardBytes && await iterator.moveNext()) {
        _throwIfCancelled(cancellation);
        discardedBytes += iterator.current.length;
      }
    } finally {
      await iterator.cancel();
    }
  }

  Future<_InspectedPdf?> _inspectFile(
    String filePath, {
    required int? expectedSize,
    required String? expectedSha256,
  }) async {
    final file = File(filePath);
    final size = await file.length();
    if (size <= 0 ||
        size > maximumFileSizeBytes ||
        (expectedSize != null && size != expectedSize) ||
        !await _hasPdfSignature(file)) {
      return null;
    }
    final digest = await _storage.sha256(filePath);
    if (expectedSha256 != null &&
        digest.toLowerCase() != expectedSha256.toLowerCase()) {
      return null;
    }
    return _InspectedPdf(fileSizeBytes: size, sha256: digest);
  }

  Future<bool> _hasPdfSignature(File file) async {
    final prefix = <int>[];
    await for (final chunk in file.openRead(0, 1024)) {
      prefix.addAll(chunk.take(1024 - prefix.length));
      if (prefix.length >= 1024) break;
    }
    return _containsPdfSignature(prefix);
  }

  bool _containsPdfSignature(List<int> bytes) {
    const signature = [0x25, 0x50, 0x44, 0x46, 0x2d];
    for (var index = 0; index <= bytes.length - signature.length; index++) {
      var matches = true;
      for (var offset = 0; offset < signature.length; offset++) {
        if (bytes[index + offset] != signature[offset]) {
          matches = false;
          break;
        }
      }
      if (matches) return true;
    }
    return false;
  }

  Future<void> _ensurePartialFilesCleaned() async {
    final cleanup = _partialCleanup ??= _storage.cleanupPartialFiles();
    try {
      await cleanup;
    } on FileSystemException {
      _partialCleanup = null;
      rethrow;
    }
  }

  void _validatePdfUrl(Uri uri, {bool isRedirect = false}) {
    try {
      LearningAssetUrl.parse(uri.toString(), field: 'pdf.url');
    } on FormatException {
      throw LearningPdfDownloadException(
        isRedirect
            ? LearningPdfDownloadErrorType.unsafeRedirect
            : LearningPdfDownloadErrorType.invalidUrl,
        isRedirect
            ? 'The PDF server redirected to an unapproved destination.'
            : 'PDF downloads are allowed only from approved Eden HTTPS hosts.',
      );
    }
  }

  bool _sameUri(Uri left, Uri right) =>
      left.scheme == right.scheme &&
      left.host.toLowerCase() == right.host.toLowerCase() &&
      left.port == right.port &&
      left.path == right.path &&
      left.query == right.query;

  bool _isRedirect(int statusCode) =>
      statusCode == HttpStatus.movedPermanently ||
      statusCode == HttpStatus.found ||
      statusCode == HttpStatus.seeOther ||
      statusCode == HttpStatus.temporaryRedirect ||
      statusCode == HttpStatus.permanentRedirect;

  String _httpErrorMessage(int statusCode) => switch (statusCode) {
        HttpStatus.notFound => 'This PDF is no longer available.',
        HttpStatus.tooManyRequests =>
          'The PDF server is busy. Please try again later.',
        >= HttpStatus.internalServerError =>
          'The PDF server is temporarily unavailable.',
        _ => 'The PDF server returned HTTP $statusCode.',
      };

  bool _isInsufficientStorage(FileSystemException error) {
    final code = error.osError?.errorCode;
    final message =
        '${error.message} ${error.osError?.message ?? ''}'.toLowerCase();
    return code == 28 ||
        code == 112 ||
        message.contains('no space') ||
        message.contains('disk full');
  }

  void _throwIfCancelled(LearningDownloadCancellation cancellation) {
    if (!cancellation.isCancelled) return;
    _throwCancellationOrNetworkError(cancellation);
  }

  Never _throwCancellationOrNetworkError(
    LearningDownloadCancellation cancellation,
  ) {
    if (cancellation.reason == LearningDownloadCancellationReason.timeout) {
      throw const LearningPdfDownloadException(
        LearningPdfDownloadErrorType.timeout,
        'The PDF download timed out. Check your connection and try again.',
      );
    }
    if (cancellation.isCancelled) {
      throw const LearningPdfDownloadException(
        LearningPdfDownloadErrorType.cancelled,
        'The PDF download was cancelled.',
      );
    }
    throw const LearningPdfDownloadException(
      LearningPdfDownloadErrorType.network,
      'The PDF could not be downloaded. Check your internet connection.',
    );
  }
}

class _InspectedPdf {
  const _InspectedPdf({required this.fileSizeBytes, required this.sha256});

  final int fileSizeBytes;
  final String sha256;
}
