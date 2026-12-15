import 'package:sqflite/sqflite.dart';

import '../../../core/database/user_database_service.dart';

class EdenAiPreferencesRepository {
  EdenAiPreferencesRepository(this._service);

  final UserDatabaseService _service;
  static const translationKey = 'eden_ai_translation';

  Future<String?> translation() async {
    final database = await _service.open();
    final rows = await database.query('user_preferences',
        columns: ['value'],
        where: 'key = ?',
        whereArgs: [translationKey],
        limit: 1);
    return rows.isEmpty ? null : '${rows.first['value']}';
  }

  Future<void> setTranslation(String translation) async {
    final database = await _service.open();
    await database.insert(
        'user_preferences',
        {
          'key': translationKey,
          'value': translation,
          'updated_at': DateTime.now().millisecondsSinceEpoch
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> clearTranslation() async {
    final database = await _service.open();
    await database.delete(
      'user_preferences',
      where: 'key = ?',
      whereArgs: [translationKey],
    );
  }
}
