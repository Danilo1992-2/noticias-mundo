import 'package:sqflite/sqflite.dart';

import '../../domain/models/geo_filter.dart';
import '../../domain/models/source.dart';
import '../../domain/repositories.dart';
import 'sql_filter.dart';

class SqliteSourceRepository implements SourceRepository {
  SqliteSourceRepository(this._db);
  final Database _db;

  @override
  Future<List<Source>> all() async {
    final rows = await _db.query('fontes', orderBy: 'continente, pais, cidade, nome');
    return rows.map(_fromRow).toList();
  }

  @override
  Future<List<Source>> activeFor(GeoFilter filter) async {
    final (where, args) = sourceFilterWhere(filter);
    final rows = await _db.rawQuery('SELECT * FROM fontes f WHERE $where ORDER BY f.nome', args);
    return rows.map(_fromRow).toList();
  }

  @override
  Future<List<String>> optionsFor(GeoLevel level, GeoFilter parent) async {
    final clauses = <String>['ativo = 1', '${level.column} IS NOT NULL'];
    final args = <Object?>[];
    for (final l in GeoLevel.values) {
      if (l.index >= level.index) break;
      final v = parent.valueOf(l);
      if (v != null) {
        clauses.add('${l.column} = ?');
        args.add(v);
      }
    }
    final rows = await _db.rawQuery(
      'SELECT DISTINCT ${level.column} AS v FROM fontes WHERE ${clauses.join(' AND ')} ORDER BY v',
      args,
    );
    return [for (final r in rows) r['v'] as String];
  }

  @override
  Future<void> setActive(int id, bool active) =>
      _db.update('fontes', {'ativo': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  @override
  Future<void> recordFetch(int id, {required bool ok, String? error, required DateTime at}) => _db.update(
        'fontes',
        {
          'ultimo_status': ok ? FetchStatus.ok.name : FetchStatus.error.name,
          'ultimo_erro': ok ? null : error,
          'atualizado_em': at.millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: [id],
      );

  static Source _fromRow(Map<String, Object?> r) => Source(
        id: r['id'] as int,
        nome: r['nome'] as String,
        url: r['url'] as String,
        idioma: r['idioma'] as String,
        tipo: r['tipo'] == 'agregador' ? SourceType.agregador : SourceType.veiculo,
        alcance: r['alcance'] as String?,
        continente: r['continente'] as String?,
        pais: r['pais'] as String?,
        regiao: r['regiao'] as String?,
        estado: r['estado'] as String?,
        cidade: r['cidade'] as String?,
        vistoNaBusca: r['visto_na_busca'] == 1,
        ativo: r['ativo'] == 1,
        obs: r['obs'] as String?,
        ultimoStatus: FetchStatus.values.asNameMap()[r['ultimo_status']] ?? FetchStatus.unknown,
        ultimoErro: r['ultimo_erro'] as String?,
        atualizadoEm: r['atualizado_em'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(r['atualizado_em'] as int),
      );
}
