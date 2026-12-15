class LearningAssetUrl {
  static const allowedHosts = {
    'awakeningchristian.org',
    'www.awakeningchristian.org',
  };

  static Uri parse(Object? value, {required String field}) {
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('$field must be a non-empty HTTPS URL.');
    }
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        !allowedHosts.contains(uri.host.toLowerCase()) ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443)) {
      throw FormatException('$field must be an HTTPS URL on the Eden website.');
    }
    return uri;
  }
}
