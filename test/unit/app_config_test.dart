import 'package:eden_bible/core/constants/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppConfig.isValidEdenGatewayUrl', () {
    test('accepts an absolute HTTPS gateway for release', () {
      expect(
        AppConfig.isValidEdenGatewayUrl(
          'https://api.example.com/api/eden-ai/stream',
          requireHttps: true,
        ),
        isTrue,
      );
    });

    test('accepts the complete OneBit streaming endpoint', () {
      const gatewayUrl =
          'https://wanderingbrook-c73ce.app.onebit.ng/api/eden-ai/stream';

      expect(
        AppConfig.isValidEdenGatewayUrl(gatewayUrl, requireHttps: true),
        isTrue,
      );
      expect(
        AppConfig.healthUriForGateway(gatewayUrl, requireHttps: true),
        Uri.parse('https://wanderingbrook-c73ce.app.onebit.ng/health'),
      );
    });

    test(
        'derives health URL from the origin and drops path, query and fragment',
        () {
      expect(
        AppConfig.healthUriForGateway(
          'https://api.example.com/api/eden-ai/stream///?source=test#fragment',
          requireHttps: true,
        ),
        Uri.parse('https://api.example.com/health'),
      );
    });

    test('returns no health URL for missing or invalid gateway configuration',
        () {
      for (final url in <String>[
        '',
        'not a URL',
        'ftp://api.example.com/api/eden-ai/stream',
        'http://api.example.com/api/eden-ai/stream',
        'https://user:password@api.example.com/api/eden-ai/stream',
      ]) {
        expect(
          AppConfig.healthUriForGateway(url, requireHttps: true),
          isNull,
          reason: 'Invalid gateway should not produce a health URL',
        );
      }
    });

    test('rejects insecure, malformed, and credential-bearing URLs', () {
      for (final url in <String>[
        '',
        'not a URL',
        'ftp://api.example.com/stream',
        'http://api.example.com/stream',
        'https://user:password@api.example.com/stream',
        'https://api.example.com/stream?token=secret',
        'https://api.example.com/stream#fragment',
      ]) {
        expect(
          AppConfig.isValidEdenGatewayUrl(url, requireHttps: true),
          isFalse,
          reason: 'Rejected URL should be invalid',
        );
      }
    });

    test('allows HTTP development endpoints only outside release', () {
      expect(
        AppConfig.isValidEdenGatewayUrl(
          'http://10.0.2.2:3000/api/eden-ai/stream',
          requireHttps: false,
        ),
        isTrue,
      );
      expect(
        AppConfig.isValidEdenGatewayUrl(
          'http://10.0.2.2:3000/api/eden-ai/stream',
          requireHttps: true,
        ),
        isFalse,
      );
    });
  });
}
