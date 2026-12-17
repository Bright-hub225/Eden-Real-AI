abstract final class AppConfig {
  static const appVersion = '1.0.0';
  static const databaseAsset = 'tools/database_audit/eden_bible_complete.db';
  static const databaseAssetSha256 =
      'dc787162d44783c6f234868407b28d9d65952551d960bf1f9359ce0678be6ed1';
  static const databaseManifestFormatVersion = 1;
  static const bibleDatabaseLogicalName = 'eden_bible_complete';
  static const emailConfirmationRedirectUrl =
      'https://awakeningchristian.org/eden-email-confirmed/';
  static const databaseManifest = <String, Object>{
    'manifestFormatVersion': 1,
    'logicalDatabaseName': 'eden_bible_complete',
    'runtimeFileName': 'eden_bible_complete_$databaseAssetSha256.db',
    'packagedAssetPath': 'tools/database_audit/eden_bible_complete.db',
    'packagedAssetSha256': databaseAssetSha256,
    'databaseSchemaVersion': '1.0.0',
    'applicationCompatibility': 'EDEN BIBLE complete database schema 1.0.0',
  };

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const edenGatewayUrl = String.fromEnvironment('EDEN_GATEWAY_URL');

  static Uri? get edenGatewayHealthUri => healthUriForGateway(
        edenGatewayUrl,
        requireHttps: isRelease,
      );

  static bool get hasSupabaseConfig =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
  static bool get hasEdenGatewayConfig =>
      isValidEdenGatewayUrl(edenGatewayUrl, requireHttps: isRelease);
  static bool get isRelease => const bool.fromEnvironment('dart.vm.product');

  static Uri? healthUriForGateway(
    String value, {
    required bool requireHttps,
  }) {
    if (value.isEmpty ||
        value.trim() != value ||
        value.runes.any((rune) => rune <= 0x20 || rune == 0x7f)) {
      return null;
    }

    final Uri uri;
    try {
      uri = Uri.parse(value);
    } on FormatException {
      return null;
    }

    if (!uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (uri.scheme != 'https' && (requireHttps || uri.scheme != 'http'))) {
      return null;
    }

    return uri.resolve('/health');
  }

  static bool isValidEdenGatewayUrl(
    String value, {
    required bool requireHttps,
  }) {
    if (value.isEmpty ||
        value.trim() != value ||
        value.runes.any((rune) => rune <= 0x20 || rune == 0x7f)) {
      return false;
    }

    final Uri uri;
    try {
      uri = Uri.parse(value);
    } on FormatException {
      return false;
    }

    if (!uri.isAbsolute ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }

    return uri.scheme == 'https' ||
        (!requireHttps && uri.scheme == 'http');
  }
}
