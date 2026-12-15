final RegExp _missingResearchValuePattern = RegExp(
  r'\b(?:unavailable|not available|not supplied)\b|\bno\b.*\bavailable\b',
  caseSensitive: false,
);

bool shouldDisplayBibleResearchDetail(String label, String value) {
  final normalizedLabel = label.toLowerCase();
  const hiddenLabelTerms = [
    'source',
    'version',
    'license',
    'licence',
    'status',
    'derivation',
    'provenance',
    'alignment method',
    'alignment confidence',
  ];
  if (hiddenLabelTerms.any(normalizedLabel.contains) ||
      value.trim().isEmpty ||
      _missingResearchValuePattern.hasMatch(label)) {
    return false;
  }

  return !_missingResearchValuePattern.hasMatch(value);
}
