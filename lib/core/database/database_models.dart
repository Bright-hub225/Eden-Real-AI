enum DatabaseRuntimeStatus {
  validCurrent,
  validOutdated,
  incompatible,
  corrupt,
  identityUnverifiable,
  missing,
  packagedUnavailable,
}

class DatabaseObject {
  const DatabaseObject(
      {required this.type,
      required this.name,
      required this.tableName,
      this.sql});

  final String type;
  final String name;
  final String tableName;
  final String? sql;
}

class DatabaseTableInfo {
  const DatabaseTableInfo(
      {required this.name, required this.columns, required this.rowCount});

  final String name;
  final List<String> columns;
  final int rowCount;
}

class DatabaseDiagnostics {
  const DatabaseDiagnostics({
    required this.fileExists,
    required this.path,
    required this.sizeBytes,
    required this.opened,
    required this.integrity,
    required this.foreignKeyViolations,
    required this.userVersion,
    required this.objects,
    required this.tables,
    required this.categories,
    this.sampleVerse,
    this.sampleVerseError,
    this.error,
    this.runtimeStatus = DatabaseRuntimeStatus.identityUnverifiable,
    this.runtimeSha256,
    this.packagedSha256,
    this.identityExplanation,
  });

  final bool fileExists;
  final String path;
  final int sizeBytes;
  final bool opened;
  final String integrity;
  final List<String> foreignKeyViolations;
  final int userVersion;
  final List<DatabaseObject> objects;
  final List<DatabaseTableInfo> tables;
  final Map<String, List<String>> categories;
  final BibleVerse? sampleVerse;
  final String? sampleVerseError;
  final String? error;
  final DatabaseRuntimeStatus runtimeStatus;
  final String? runtimeSha256;
  final String? packagedSha256;
  final String? identityExplanation;

  Map<String, int> get categoryRowCounts {
    final counts = <String, int>{};
    for (final entry in categories.entries) {
      var count = 0;
      for (final tableName in entry.value) {
        for (final table in tables) {
          if (table.name == tableName) count += table.rowCount;
        }
      }
      counts[entry.key] = count;
    }
    return counts;
  }
}

class BibleVerse {
  const BibleVerse(
      {required this.book,
      required this.chapter,
      required this.verse,
      required this.text});

  final String book;
  final int chapter;
  final int verse;
  final String text;
}

class BibleLocation {
  const BibleLocation({required this.book, required this.chapter});

  final String book;
  final int chapter;
}
