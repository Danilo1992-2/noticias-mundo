import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../domain/repositories.dart';

/// Importa `assets/sources.json` para a tabela `fontes`. Roda na primeira
/// execução e sempre que o arquivo mudar (comparando um hash): insere fontes
/// novas e atualiza metadados das existentes, preservando o "ativo" escolhido
/// pelo usuário.
class SourceSeeder {
  SourceSeeder(this._db, this._prefs);

  final Database _db;
  final PreferencesRepository _prefs;

  Future<bool> seed(String json) async {
    final hash = fnv1a(json).toRadixString(16);
    if (await _prefs.get(PrefKeys.sourcesHash) == hash) return false;

    final entries = (jsonDecode(json) as List<dynamic>).cast<Map<String, dynamic>>();
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final e in entries) {
        final meta = {
          'nome': e['nome'],
          'idioma': e['idioma'] ?? 'en',
          'tipo': e['tipo'] == 'agregador' ? 'agregador' : 'veiculo',
          'alcance': e['alcance'],
          'continente': e['continente'],
          'pais': e['pais'],
          'regiao': e['regiao'],
          'estado': e['estado'],
          'cidade': e['cidade'],
          'visto_na_busca': e['visto_na_busca'] == true ? 1 : 0,
          'obs': e['obs'],
        };
        batch.insert(
          'fontes',
          {...meta, 'url': e['url'], 'ativo': e['ativo'] == false ? 0 : 1},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        batch.update('fontes', meta, where: 'url = ?', whereArgs: [e['url']]);
      }
      await batch.commit(noResult: true);
    });
    await _prefs.set(PrefKeys.sourcesHash, hash);
    return true;
  }

  static int fnv1a(String s) {
    var hash = 0x811c9dc5;
    for (final unit in s.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }
}
