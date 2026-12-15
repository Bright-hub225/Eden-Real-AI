enum OriginalLanguage {
  hebrew,
  greek,
}

OriginalLanguage? originalLanguageForResearchCategory(String? category) {
  return switch (category) {
    'hebrew_lexicon' => OriginalLanguage.hebrew,
    'greek_lexicon' => OriginalLanguage.greek,
    _ => null,
  };
}
