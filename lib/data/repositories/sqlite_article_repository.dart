import 'package:sqflite/sqflite.dart';

import '../../core/text_utils.dart';
import '../../core/url_utils.dart';
import '../../domain/models/article.dart';
import '../../domain/models/article_content.dart';
import '../../domain/models/feed_item.dart';
import '../../domain/models/geo_filter.dart';
import '../../domain/models/source.dart';
import '../../domain/repositories.dart';
import 'sql_filter.dart';

class SqliteArticleRepository implements ArticleRepository {
  SqliteArticleRepository(this._db);
  final Database _db;

  static const _select = '''
    SELECT m.id, m.fonte_id, m.url, m.titulo, m.resumo, m.imagem_url, m.veiculo_origem,
           m.idioma, m.publicado_em, f.nome AS fonte_nome, f.pais, f.cidade, f.tipo,
           t.texto AS titulo_traduzido,
           CASE WHEN fav.materia_id IS NULL THEN 0 ELSE 1 END AS favorito
    FROM materias m
    JOIN fontes f ON f.id = m.fonte_id
    LEFT JOIN traducoes t ON t.materia_id = m.id AND t.campo = 'titulo'
    LEFT JOIN favoritos fav ON fav.materia_id = m.id
  ''';

  @override
  Future<int> saveFeedItems(Source source, List<FeedItem> items,
      {required DateTime now, required Duration maxAge}) async {
    if (items.isEmpty) return 0;
    final cutoff = now.subtract(maxAge);
    return _db.transaction((txn) async {
      final before = Sqflite.firstIntValue(
              await txn.rawQuery('SELECT COUNT(*) FROM materias WHERE fonte_id = ?', [source.id])) ??
          0;
      final batch = txn.batch();
      for (final item in items) {
        var published = item.published ?? now;
        if (published.isAfter(now)) published = now;
        if (published.isBefore(cutoff)) continue;
        final key = titleKey(item.title);
        batch.insert(
          'materias',
          {
            'fonte_id': source.id,
            'url': item.link,
            'url_chave': urlKey(item.link),
            'titulo_chave': key.isEmpty ? urlKey(item.link) : key,
            'guid': item.guid,
            'titulo': item.title,
            'resumo': item.summary,
            'imagem_url': item.imageUrl,
            'veiculo_origem': item.publisher,
            'idioma': source.idioma,
            'busca': key,
            'publicado_em': published.millisecondsSinceEpoch,
            'coletado_em': now.millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
      final after = Sqflite.firstIntValue(
              await txn.rawQuery('SELECT COUNT(*) FROM materias WHERE fonte_id = ?', [source.id])) ??
          0;
      return after - before;
    });
  }

  @override
  Future<List<Article>> list(GeoFilter filter, {int limit = 300}) async {
    final (where, args) = sourceFilterWhere(filter);
    final rows = await _db.rawQuery(
      '$_select WHERE $where ORDER BY m.publicado_em DESC LIMIT ?',
      [...args, limit],
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<Article?> byId(int id) async {
    final rows = await _db.rawQuery('$_select WHERE m.id = ?', [id]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<List<Article>> search(String query, {bool favoritesOnly = false, int limit = 200}) async {
    final words = titleKey(query).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    final clauses = [for (final _ in words) r"m.busca LIKE ? ESCAPE '\'"];
    if (favoritesOnly) clauses.add('fav.materia_id IS NOT NULL');
    final args = [for (final w in words) '%${_escapeLike(w)}%'];
    final rows = await _db.rawQuery(
      '$_select WHERE ${clauses.join(' AND ')} ORDER BY m.publicado_em DESC LIMIT ?',
      [...args, limit],
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<List<Article>> favorites() async {
    final rows = await _db.rawQuery('$_select WHERE fav.materia_id IS NOT NULL ORDER BY fav.criado_em DESC');
    return rows.map(_fromRow).toList();
  }

  @override
  Future<void> setFavorite(int id, bool favorite) async {
    if (favorite) {
      await _db.insert('favoritos', {'materia_id': id, 'criado_em': DateTime.now().millisecondsSinceEpoch},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      await _db.delete('favoritos', where: 'materia_id = ?', whereArgs: [id]);
    }
  }

  @override
  Future<int> purgeOlderThan(DateTime cutoff) => _db.delete(
        'materias',
        where: 'publicado_em < ? AND id NOT IN (SELECT materia_id FROM favoritos)',
        whereArgs: [cutoff.millisecondsSinceEpoch],
      );

  @override
  Future<ArticleContent?> content(int id) async {
    final rows = await _db.query('conteudos', where: 'materia_id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return ArticleContent(
      status: ContentStatus.values.byName(r['status'] as String),
      finalUrl: r['url_final'] as String?,
      leadImage: r['imagem_principal'] as String?,
      blocks: ArticleContent.decodeBlocks(r['blocos_json'] as String?),
      reason: r['motivo'] as String?,
    );
  }

  @override
  Future<void> saveContent(int id, ArticleContent content) => _db.insert(
        'conteudos',
        {
          'materia_id': id,
          'status': content.status.name,
          'url_final': content.finalUrl,
          'imagem_principal': content.leadImage,
          'blocos_json': ArticleContent.encodeBlocks(content.blocks),
          'motivo': content.reason,
          'extraido_em': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  @override
  Future<void> updateImage(int id, String imageUrl) =>
      _db.update('materias', {'imagem_url': imageUrl}, where: 'id = ? AND imagem_url IS NULL', whereArgs: [id]);

  static String _escapeLike(String s) =>
      s.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');

  static Article _fromRow(Map<String, Object?> r) => Article(
        id: r['id'] as int,
        sourceId: r['fonte_id'] as int,
        url: r['url'] as String,
        titulo: r['titulo'] as String,
        resumo: r['resumo'] as String?,
        imagemUrl: r['imagem_url'] as String?,
        veiculoOrigem: r['veiculo_origem'] as String?,
        idioma: r['idioma'] as String,
        publicadoEm: DateTime.fromMillisecondsSinceEpoch(r['publicado_em'] as int),
        sourceName: r['fonte_nome'] as String,
        pais: r['pais'] as String?,
        cidade: r['cidade'] as String?,
        sourceIsAggregator: r['tipo'] == 'agregador',
        tituloTraduzido: r['titulo_traduzido'] as String?,
        favorito: r['favorito'] == 1,
      );
}

class SqliteTranslationStore implements TranslationStore {
  SqliteTranslationStore(this._db);
  final Database _db;

  @override
  Future<String?> get(int articleId, String field) async {
    final rows = await _db.query('traducoes',
        columns: ['texto'], where: 'materia_id = ? AND campo = ?', whereArgs: [articleId, field]);
    return rows.isEmpty ? null : rows.first['texto'] as String;
  }

  @override
  Future<Map<int, String>> getMany(List<int> articleIds, String field) async {
    if (articleIds.isEmpty) return const {};
    final result = <int, String>{};
    for (var i = 0; i < articleIds.length; i += 500) {
      final ids = articleIds.sublist(i, (i + 500).clamp(0, articleIds.length));
      final rows = await _db.query('traducoes',
          columns: ['materia_id', 'texto'],
          where: 'campo = ? AND materia_id IN (${List.filled(ids.length, '?').join(',')})',
          whereArgs: [field, ...ids]);
      for (final r in rows) {
        result[r['materia_id'] as int] = r['texto'] as String;
      }
    }
    return result;
  }

  @override
  Future<void> put(int articleId, String field, String text) async {
    await _db.transaction((txn) async {
      await txn.insert(
        'traducoes',
        {'materia_id': articleId, 'campo': field, 'texto': text, 'criado_em': DateTime.now().millisecondsSinceEpoch},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      if (field == 'titulo') {
        // Permite buscar tanto pelo título original quanto pelo traduzido.
        final rows = await txn.query('materias', columns: ['titulo'], where: 'id = ?', whereArgs: [articleId]);
        if (rows.isNotEmpty) {
          final busca = '${titleKey(rows.first['titulo'] as String)} ${titleKey(text)}';
          await txn.update('materias', {'busca': busca}, where: 'id = ?', whereArgs: [articleId]);
        }
      }
    });
  }
}
