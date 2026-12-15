class LearningCategory {
  const LearningCategory({
    required this.id,
    required this.name,
    required this.slug,
  });

  final int id;
  final String name;
  final String slug;

  factory LearningCategory.fromJson(Map<String, Object?> json) {
    final id = _requiredPositiveInt(json['id'], 'id');
    final name = _requiredString(json['name'], 'name');
    final slug = _requiredString(json['slug'], 'slug');
    return LearningCategory(id: id, name: name, slug: slug);
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'slug': slug,
      };

  static int _requiredPositiveInt(Object? value, String field) {
    final parsed = value is int ? value : int.tryParse('$value');
    if (parsed == null || parsed <= 0) {
      throw FormatException(
          'Learning category $field must be a positive integer.');
    }
    return parsed;
  }

  static String _requiredString(Object? value, String field) {
    if (value is! String || value.trim().isEmpty) {
      throw FormatException(
          'Learning category $field must be a non-empty string.');
    }
    return value.trim();
  }
}
