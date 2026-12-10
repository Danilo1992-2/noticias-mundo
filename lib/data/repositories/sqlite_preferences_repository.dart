import 'package:sqflite/sqflite.dart';

import '../../domain/repositories.dart';

class SqlitePreferencesRepository implements PreferencesRepository {
  SqlitePreferencesRepository(this._db);
  final Database _db;

  @override
  Future<String?> get(String key) async {
    final rows = await _db.query('preferencias', columns: ['valor'], where: 'chave = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['valor'] as String?;
  }

  @override
  Future<void> set(String key, String? value) async {
    if (value == null) {
      await _db.delete('preferencias', where: 'chave = ?', whereArgs: [key]);
    } else {
      await _db.insert('preferencias', {'chave': key, 'valor': value},
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }
}
