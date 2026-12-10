import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/data/db/app_database.dart';
import 'package:mundonews/data/db/migrations.dart';
import 'package:mundonews/data/db/source_seeder.dart';
import 'package:mundonews/data/repositories/sqlite_article_repository.dart';
import 'package:mundonews/data/repositories/sqlite_preferences_repository.dart';
import 'package:mundonews/data/repositories/sqlite_source_repository.dart';
import 'package:mundonews/domain/models/article_content.dart';
import 'package:mundonews/domain/models/feed_item.dart';
import 'package:mundonews/domain/models/geo_filter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Database db;
  late SqliteSourceRepository sources;
  late SqliteArticleRepository articles;
  late SqliteTranslationStore translations;
  late SqlitePreferencesRepository prefs;
  final now = DateTime(2026, 12, 10, 12);

  final seedJson = jsonEncode([
    {'nome': 'g1', 'url': 'https://g1.test/rss', 'idioma': 'pt', 'tipo': 'veiculo', 'alcance': 'nacional/internacional', 'continente': 'América do Sul', 'pais': 'Brasil', 'regiao': null, 'estado': null, 'cidade': null, 'visto_na_busca': true},
    {'nome': 'Folha BV', 'url': 'https://fbv.test/feed', 'idioma': 'pt', 'tipo': 'veiculo', 'alcance': 'cidade', 'continente': 'América do Sul', 'pais': 'Brasil', 'regiao': 'Norte', 'estado': 'RR', 'cidade': 'Boa Vista', 'ativo': true},
    {'nome': 'GN Boa Vista', 'url': 'https://news.google.test/bv', 'idioma': 'pt', 'tipo': 'agregador', 'alcance': 'cidade', 'continente': 'América do Sul', 'pais': 'Brasil', 'regiao': 'Norte', 'estado': 'RR', 'cidade': 'Boa Vista', 'ativo': false},
    {'nome': 'BBC', 'url': 'https://bbc.test/rss', 'idioma': 'en', 'tipo': 'veiculo', 'alcance': 'nacional/internacional', 'continente': 'Europa', 'pais': 'Reino Unido'},
  ]);

  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    prefs = SqlitePreferencesRepository(db);
    sources = SqliteSourceRepository(db);
    articles = SqliteArticleRepository(db);
    translations = SqliteTranslationStore(db);
    await SourceSeeder(db, prefs).seed(seedJson);
  });

  tearDown(() => db.close());

  test('migrações são contínuas a partir da versão 1', () {
    for (var v = 1; v <= schemaVersion; v++) {
      expect(migrations[v], isNotEmpty, reason: 'versão $v');
    }
  });

  test('importa fontes e não reimporta o mesmo arquivo', () async {
    expect(await sources.all(), hasLength(4));
    expect(await SourceSeeder(db, prefs).seed(seedJson), isFalse);
  });

  test('reimportação preserva o "ativo" escolhido pelo usuário', () async {
    final bv = (await sources.all()).firstWhere((s) => s.nome == 'Folha BV');
    await sources.setActive(bv.id, false);
    await SourceSeeder(db, prefs).seed('$seedJson ');
    expect((await sources.all()).firstWhere((s) => s.nome == 'Folha BV').ativo, isFalse);
  });

  test('o arquivo sources.json do app é válido e sem URLs repetidas', () async {
    final list = (jsonDecode(File('assets/sources.json').readAsStringSync()) as List).cast<Map<String, dynamic>>();
    expect(list.map((e) => e['url']).toSet(), hasLength(list.length));
    final dir = Directory.systemTemp.createTempSync('mundonews');
    final fresh = await AppDatabase.open(factory: databaseFactoryFfi, path: '${dir.path}/t.db');
    await SourceSeeder(fresh, SqlitePreferencesRepository(fresh)).seed(File('assets/sources.json').readAsStringSync());
    expect(await SqliteSourceRepository(fresh).all(), hasLength(list.length));
    await fresh.close();
    dir.deleteSync(recursive: true);
  });

  test('"Mundo" usa só veículos nacionais/internacionais; cascata filtra por nível', () async {
    expect((await sources.activeFor(GeoFilter.world)).map((s) => s.nome), unorderedEquals(['g1', 'BBC']));
    final norte = GeoFilter.world
        .select(GeoLevel.continente, 'América do Sul')
        .select(GeoLevel.pais, 'Brasil')
        .select(GeoLevel.regiao, 'Norte');
    expect((await sources.activeFor(norte)).map((s) => s.nome), ['Folha BV']);
    expect(await sources.optionsFor(GeoLevel.continente, GeoFilter.world), ['América do Sul', 'Europa']);
    expect(await sources.optionsFor(GeoLevel.cidade, norte), ['Boa Vista']);
  });

  test('evita duplicados por URL canônica e por título; ignora itens velhos', () async {
    final g1 = (await sources.all()).firstWhere((s) => s.nome == 'g1');
    final bbc = (await sources.all()).firstWhere((s) => s.nome == 'BBC');
    final items = [
      FeedItem(title: 'Chuva em São Paulo', link: 'https://g1.test/a?utm_source=rss', published: now),
      FeedItem(title: 'Outra', link: 'https://www.g1.test/a', published: now),
      FeedItem(title: 'chuva em sao paulo!', link: 'https://g1.test/b', published: now),
      FeedItem(title: 'Velha', link: 'https://g1.test/c', published: now.subtract(const Duration(days: 8))),
    ];
    expect(await articles.saveFeedItems(g1, items, now: now, maxAge: const Duration(days: 7)), 1);
    expect(await articles.saveFeedItems(g1, items, now: now, maxAge: const Duration(days: 7)), 0);
    await articles.saveFeedItems(bbc, [FeedItem(title: 'News', link: 'https://bbc.test/n', published: now)],
        now: now, maxAge: const Duration(days: 7));
    final world = await articles.list(GeoFilter.world);
    expect(world.map((a) => a.titulo), unorderedEquals(['Chuva em São Paulo', 'News']));
  });

  test('busca ignora acentos e encontra pelo título traduzido; favoritos sobrevivem ao expurgo', () async {
    final bbc = (await sources.all()).firstWhere((s) => s.nome == 'BBC');
    await articles.saveFeedItems(bbc, [
      FeedItem(title: 'Floods in Brazil', link: 'https://bbc.test/1', published: now.subtract(const Duration(days: 6))),
      FeedItem(title: 'Elections', link: 'https://bbc.test/2', published: now.subtract(const Duration(days: 6))),
    ], now: now, maxAge: const Duration(days: 7));
    final list = await articles.list(GeoFilter.world);
    final floods = list.firstWhere((a) => a.titulo.startsWith('Floods'));
    await translations.put(floods.id, 'titulo', 'Enchentes no Brasil e na Região');
    expect((await articles.search('regiao')).single.id, floods.id);
    expect((await articles.search('FLOODS')).single.tituloTraduzido, 'Enchentes no Brasil e na Região');

    await articles.setFavorite(floods.id, true);
    expect((await articles.search('brasil', favoritesOnly: true)).single.id, floods.id);
    await articles.saveContent(floods.id, const ArticleContent(status: ContentStatus.ok, blocks: [ContentBlock.paragraph('x')]));

    final removed = await articles.purgeOlderThan(now);
    expect(removed, 1);
    final remaining = await articles.favorites();
    expect(remaining.single.id, floods.id);
    expect((await articles.content(floods.id))!.blocks.single.text, 'x');
    expect(await translations.get(floods.id, 'titulo'), isNotNull);
  });

  test('apagar matéria apaga tradução e conteúdo (cascata)', () async {
    final bbc = (await sources.all()).firstWhere((s) => s.nome == 'BBC');
    await articles.saveFeedItems(bbc, [FeedItem(title: 'Old', link: 'https://bbc.test/o', published: now.subtract(const Duration(days: 6)))],
        now: now, maxAge: const Duration(days: 7));
    final a = (await articles.list(GeoFilter.world)).single;
    await translations.put(a.id, 'titulo', 'Velha');
    await articles.saveContent(a.id, const ArticleContent(status: ContentStatus.paywall));
    await articles.purgeOlderThan(now);
    expect(await translations.get(a.id, 'titulo'), isNull);
    expect(await articles.content(a.id), isNull);
  });
}
