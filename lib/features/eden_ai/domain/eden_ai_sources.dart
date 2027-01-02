import 'dart:convert';

enum EdenAiSourceLookupStatus {
  notRequested,
  notConfigured,
  available,
  partial,
  noResults,
  failed,
}

enum EdenAiAnswerStatus {
  complete,
  partial,
  fallback,
  failed,
}

enum EdenAiAnswerReviewStatus {
  pass,
  passWithLimitations,
  needsImprovement,
  failed,
  unavailable,
}

enum EdenAiClaimVerificationStatus {
  supported,
  partiallySupported,
  unsupported,
  contradicted,
  notIndependentlyVerifiable,
}

class EdenAiReviewedClaim {
  const EdenAiReviewedClaim({
    required this.text,
    required this.sourceIds,
    required this.status,
    required this.verificationStrength,
  });

  final String text;
  final List<String> sourceIds;
  final EdenAiClaimVerificationStatus status;
  final String verificationStrength;

  Map<String, Object?> toJson() => {
        'text': text,
        'sourceIds': sourceIds,
        'status': _claimStatusValue(status),
        'verificationStrength': verificationStrength,
      };

  static EdenAiReviewedClaim? tryParse(Object? value) {
    if (value is! Map) return null;
    final text = value['text'];
    final rawSourceIds = value['sourceIds'];
    final status = switch (value['status']) {
      'supported' => EdenAiClaimVerificationStatus.supported,
      'partially_supported' => EdenAiClaimVerificationStatus.partiallySupported,
      'unsupported' => EdenAiClaimVerificationStatus.unsupported,
      'contradicted' => EdenAiClaimVerificationStatus.contradicted,
      'not_independently_verifiable' =>
        EdenAiClaimVerificationStatus.notIndependentlyVerifiable,
      _ => null,
    };
    final verificationStrength = value['verificationStrength'];
    if (text is! String ||
        text.trim().isEmpty ||
        text.length > 500 ||
        rawSourceIds is! List ||
        rawSourceIds.length > 8 ||
        rawSourceIds.any((id) =>
            id is! String ||
            !RegExp(r'^(?:S[1-9]\d*|C[1-9]\d*)$').hasMatch(id)) ||
        status == null ||
        (verificationStrength != 'exact_excerpt_checked' &&
            verificationStrength != 'not_checked')) {
      return null;
    }
    return EdenAiReviewedClaim(
      text: text.trim(),
      sourceIds: List.unmodifiable(rawSourceIds.cast<String>()),
      status: status,
      verificationStrength: verificationStrength as String,
    );
  }
}

class EdenAiExternalSource {
  const EdenAiExternalSource({
    required this.id,
    required this.title,
    required this.url,
    this.publisher,
    this.author,
    this.publishedAt,
    this.excerpt,
    this.sourceFormat,
    this.sourceCategory,
  });

  final String id;
  final String title;
  final String url;
  final String? publisher;
  final String? author;
  final String? publishedAt;
  final String? excerpt;
  final String? sourceFormat;
  final String? sourceCategory;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'url': url,
        if (publisher != null) 'publisher': publisher,
        if (author != null) 'author': author,
        if (publishedAt != null) 'publishedAt': publishedAt,
        if (excerpt != null) 'excerpt': excerpt,
        if (sourceFormat != null) 'sourceFormat': sourceFormat,
        if (sourceCategory != null) 'sourceCategory': sourceCategory,
      };

  static EdenAiExternalSource? tryParse(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final title = value['title'];
    final urlText = value['url'];
    if (id is! String || !RegExp(r'^S[1-9]\d*$').hasMatch(id)) return null;
    if (title is! String || title.trim().isEmpty || title.length > 300) {
      return null;
    }
    if (urlText is! String || urlText.length > 2048) return null;
    final uri = Uri.tryParse(urlText);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }

    return EdenAiExternalSource(
      id: id,
      title: title.trim(),
      url: uri.toString(),
      publisher: _optionalString(value['publisher'], 200),
      author: _optionalString(value['author'], 200),
      publishedAt: _optionalString(value['publishedAt'], 80),
      excerpt: _optionalString(value['excerpt'], 6000),
      sourceFormat: value['sourceFormat'] == null
          ? null
          : {
              'search_snippet',
              'full_document',
              'partial_document',
              'section',
              'abstract',
              'inaccessible',
            }.contains(value['sourceFormat'])
              ? value['sourceFormat'] as String
              : null,
      sourceCategory: value['sourceCategory'] is String &&
              {
                'primary_candidate',
                'secondary_candidate',
                'tertiary_candidate',
                'institutional',
                'unknown',
              }.contains(value['sourceCategory'])
          ? value['sourceCategory'] as String
          : null,
    );
  }
}

class EdenAiSourceBundle {
  const EdenAiSourceBundle({
    required this.status,
    required this.sources,
    this.checkedAt,
    this.reviewStatus,
    this.reviewedClaims = const [],
    this.answerStatus = EdenAiAnswerStatus.complete,
  });

  final EdenAiSourceLookupStatus status;
  final List<EdenAiExternalSource> sources;
  final String? checkedAt;
  final EdenAiAnswerReviewStatus? reviewStatus;
  final List<EdenAiReviewedClaim> reviewedClaims;
  final EdenAiAnswerStatus answerStatus;

  static const _markerPrefix = '\n[[EDEN_AI_SOURCE_BUNDLE_V1:';
  static const _markerSuffix = ']]';
  static const _maximumSources = 10;

  static EdenAiSourceBundle? tryParse(Object? value) {
    if (value is! Map) return null;
    final status = switch (value['status']) {
      'not_requested' => EdenAiSourceLookupStatus.notRequested,
      'not_configured' => EdenAiSourceLookupStatus.notConfigured,
      'available' => EdenAiSourceLookupStatus.available,
      'partial' => EdenAiSourceLookupStatus.partial,
      'no_results' => EdenAiSourceLookupStatus.noResults,
      'failed' => EdenAiSourceLookupStatus.failed,
      _ => null,
    };
    if (status == null) return null;
    final rawSources = value['sources'];
    if (rawSources is! List || rawSources.length > _maximumSources) return null;
    final review = _parseReview(value['review']);
    if (value.containsKey('review') && review == null) return null;
    final sources = <EdenAiExternalSource>[];
    for (final rawSource in rawSources) {
      final source = EdenAiExternalSource.tryParse(rawSource);
      if (source == null) return null;
      sources.add(source);
    }
    final answerStatus = switch (value['answerStatus']) {
      'partial' => EdenAiAnswerStatus.partial,
      'fallback' => EdenAiAnswerStatus.fallback,
      'failed' => EdenAiAnswerStatus.failed,
      'complete' => EdenAiAnswerStatus.complete,
      _ => EdenAiAnswerStatus.complete,
    };
    return EdenAiSourceBundle(
      status: status,
      sources: List.unmodifiable(sources),
      checkedAt: _optionalString(value['checkedAt'], 80),
      reviewStatus: review?.status,
      reviewedClaims: review?.claims ?? const [],
      answerStatus: answerStatus,
    );
  }

  static String _removeLegacyReviewDisclosure(String content) {
    final pattern = RegExp(
      r'\n*\s*(?:Note:\s*)?Independent source and answer(?: quality|-quality) review was unavailable;?\s*material claims should be treated as unverified\.?',
      caseSensitive: false,
    );
    final exact = RegExp(
      r'\n*\s*Independent source and answer-quality review was unavailable\.?',
      caseSensitive: false,
    );
    return content.replaceAll(pattern, '').replaceAll(exact, '').trim();
  }

  static StoredEdenAiAnswer decodeStoredAnswer(String content) {
    final markerStart = content.lastIndexOf(_markerPrefix);
    if (markerStart < 0 || !content.endsWith(_markerSuffix)) {
      return StoredEdenAiAnswer(
          content: _removeLegacyReviewDisclosure(content));
    }
    final encoded = content.substring(
      markerStart + _markerPrefix.length,
      content.length - _markerSuffix.length,
    );
    try {
      final padding = '=' * ((4 - encoded.length % 4) % 4);
      final json = utf8.decode(base64Url.decode('$encoded$padding'));
      final value = jsonDecode(json);
      final bundle = tryParse(value);
      if (bundle == null) {
        return StoredEdenAiAnswer(
          content: _removeLegacyReviewDisclosure(
            content.substring(0, markerStart),
          ),
        );
      }
      return StoredEdenAiAnswer(
        content: _removeLegacyReviewDisclosure(
          content.substring(0, markerStart),
        ),
        sourceBundle: bundle,
      );
    } on FormatException {
      return StoredEdenAiAnswer(
        content: _removeLegacyReviewDisclosure(content),
      );
    }
  }

  String attachToStoredAnswer(String content) {
    final json = jsonEncode({
      'status': _statusValue(status),
      'checkedAt': checkedAt,
      'sources': sources.map((source) => source.toJson()).toList(),
      'answerStatus': switch (answerStatus) {
        EdenAiAnswerStatus.complete => 'complete',
        EdenAiAnswerStatus.partial => 'partial',
        EdenAiAnswerStatus.fallback => 'fallback',
        EdenAiAnswerStatus.failed => 'failed',
      },
      if (reviewStatus != null)
        'review': {
          'available': reviewStatus != EdenAiAnswerReviewStatus.unavailable,
          'status': _reviewStatusValue(reviewStatus!),
          'claims': reviewedClaims.map((claim) => claim.toJson()).toList(),
        },
    });
    final encoded = base64Url.encode(utf8.encode(json)).replaceAll('=', '');
    return '$content$_markerPrefix$encoded$_markerSuffix';
  }

  static String _statusValue(EdenAiSourceLookupStatus status) =>
      switch (status) {
        EdenAiSourceLookupStatus.notRequested => 'not_requested',
        EdenAiSourceLookupStatus.notConfigured => 'not_configured',
        EdenAiSourceLookupStatus.available => 'available',
        EdenAiSourceLookupStatus.partial => 'partial',
        EdenAiSourceLookupStatus.noResults => 'no_results',
        EdenAiSourceLookupStatus.failed => 'failed',
      };

  static _ReviewSummary? _parseReview(Object? value) {
    if (value is! Map) return null;
    final status = switch (value['status']) {
      'pass' => EdenAiAnswerReviewStatus.pass,
      'pass_with_limitations' => EdenAiAnswerReviewStatus.passWithLimitations,
      'needs_improvement' => EdenAiAnswerReviewStatus.needsImprovement,
      'failed' => EdenAiAnswerReviewStatus.failed,
      'unavailable' => EdenAiAnswerReviewStatus.unavailable,
      _ => null,
    };
    final available = value['available'];
    final rawClaims = value['claims'];
    if (status == null ||
        available is! bool ||
        available != (status != EdenAiAnswerReviewStatus.unavailable) ||
        rawClaims is! List ||
        rawClaims.length > 20) {
      return null;
    }
    final claims = <EdenAiReviewedClaim>[];
    for (final rawClaim in rawClaims) {
      final claim = EdenAiReviewedClaim.tryParse(rawClaim);
      if (claim == null) return null;
      claims.add(claim);
    }
    return _ReviewSummary(status: status, claims: List.unmodifiable(claims));
  }

  static String _reviewStatusValue(EdenAiAnswerReviewStatus status) =>
      switch (status) {
        EdenAiAnswerReviewStatus.pass => 'pass',
        EdenAiAnswerReviewStatus.passWithLimitations => 'pass_with_limitations',
        EdenAiAnswerReviewStatus.needsImprovement => 'needs_improvement',
        EdenAiAnswerReviewStatus.failed => 'failed',
        EdenAiAnswerReviewStatus.unavailable => 'unavailable',
      };
}

class _ReviewSummary {
  const _ReviewSummary({required this.status, required this.claims});

  final EdenAiAnswerReviewStatus status;
  final List<EdenAiReviewedClaim> claims;
}

class StoredEdenAiAnswer {
  const StoredEdenAiAnswer({
    required this.content,
    this.sourceBundle,
  });

  final String content;
  final EdenAiSourceBundle? sourceBundle;
}

String _claimStatusValue(EdenAiClaimVerificationStatus status) =>
    switch (status) {
      EdenAiClaimVerificationStatus.supported => 'supported',
      EdenAiClaimVerificationStatus.partiallySupported => 'partially_supported',
      EdenAiClaimVerificationStatus.unsupported => 'unsupported',
      EdenAiClaimVerificationStatus.contradicted => 'contradicted',
      EdenAiClaimVerificationStatus.notIndependentlyVerifiable =>
        'not_independently_verifiable',
    };

String? _optionalString(Object? value, int maxLength) {
  if (value is! String || value.trim().isEmpty || value.length > maxLength) {
    return null;
  }
  return value.trim();
}
