import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'migrations.dart';

abstract final class AppDatabase {
  static const fileName = 'mundonews.db';

  /// Abre o banco aplicando as migrações pendentes em ordem. [factory] e
  /// [path] permitem testes com `sqflite_common_ffi` em memória.
  static Future<Database> open({DatabaseFactory? factory, String? path, int version = schemaVersion}) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await dbFactory.getDatabasesPath(), fileName);
    return dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, v) => migrate(db, 0, v),
        onUpgrade: (db, from, to) => migrate(db, from, to),
      ),
    );
  }

  static Future<void> migrate(Database db, int from, int to) async {
    for (var v = from + 1; v <= to; v++) {
      final steps = migrations[v];
      if (steps == null) throw StateError('Migração $v ausente');
      final batch = db.batch();
      for (final sql in steps) {
        batch.execute(sql);
      }
      await batch.commit(noResult: true);
    }
  }
}
