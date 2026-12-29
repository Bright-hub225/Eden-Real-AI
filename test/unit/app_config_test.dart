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
          'https://icyfirefly-214ef.app.onebit.ng/api/eden-ai/stream';

      expect(
        AppConfig.isValidEdenGatewayUrl(gatewayUrl, requireHttps: true),
        isTrue,
      );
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
