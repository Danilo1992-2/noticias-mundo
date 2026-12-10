import 'dart:async';

import 'package:mundonews/core/text_utils.dart';
import 'package:mundonews/domain/models/article.dart';
import 'package:mundonews/domain/models/article_content.dart';
import 'package:mundonews/domain/models/feed_item.dart';
import 'package:mundonews/domain/models/geo_filter.dart';
import 'package:mundonews/domain/models/source.dart';
import 'package:mundonews/domain/ports.dart';
import 'package:mundonews/domain/repositories.dart';

class FakeClock implements Clock {
  FakeClock(this.current);
  DateTime current;
  @override
  DateTime now() => current;
}

String? geoValue(Source s, GeoLevel level) => switch (level) {
      GeoLevel.continente => s.continente,
      GeoLevel.pais => s.pais,
      GeoLevel.regiao => s.regiao,
      GeoLevel.estado => s.estado,
      GeoLevel.cidade => s.cidade,
    };

/// Fonte com classificação geográfica completa (filtros e tela de fontes).
Source geoSource(
  int id, {
  String nome = 'Fonte',
  String? continente,
  String? pais,
  String? regiao,
  String? estado,
  String? cidade,
  bool ativo = true,
  FetchStatus status = FetchStatus.unknown,
  String? erro,
  String? obs,
}) =>
    Source(
      id: id,
      nome: nome,
      url: 'https://g$id.test/rss',
      idioma: 'pt',
      tipo: SourceType.veiculo,
      alcance: cidade != null ? 'cidade' : (estado != null ? 'estado' : 'nacional/internacional'),
      continente: continente,
      pais: pais,
      regiao: regiao,
      estado: estado,
      cidade: cidade,
      ativo: ativo,
      ultimoStatus: status,
      ultimoErro: erro,
      obs: obs,
      atualizadoEm: status == FetchStatus.unknown ? null : DateTime(2026, 12, 10, 11),
    );

Source source(int id, {String nome = 'Fonte', String idioma = 'en', String? pais = 'Brasil', String? cidade, bool ativo = true, SourceType tipo = SourceType.veiculo}) =>
    Source(id: id, nome: '$nome $id', url: 'https://f$id.test/rss', idioma: idioma, tipo: tipo, pais: pais, cidade: cidade, ativo: ativo, alcance: 'nacional/internacional', continente: 'América do Sul');

class FakePrefs implements PreferencesRepository {
  final values = <String, String>{};
  @override
  Future<String?> get(String key) async => values[key];
  @override
  Future<void> set(String key, String? value) async => value == null ? values.remove(key) : values[key] = value;
}

class FakeSourceRepository implements SourceRepository {
  FakeSourceRepository(this.sources);
  List<Source> sources;
  final recorded = <int, bool>{};
  GeoFilter? lastFilter;

  @override
  Future<List<Source>> all() async => sources;
  /// Como o SQL real: "Mundo" = nacionais/internacionais; senão casa todos os níveis.
  @override
  Future<List<Source>> activeFor(GeoFilter filter) async {
    lastFilter = filter;
    return sources.where((s) {
      if (!s.ativo) return false;
      if (filter.isWorld) return s.alcance == 'nacional/internacional';
      return GeoLevel.values.every((l) => filter.valueOf(l) == null || geoValue(s, l) == filter.valueOf(l));
    }).toList();
  }

  @override
  Future<List<String>> optionsFor(GeoLevel level, GeoFilter parent) async {
    String? value(Source s) => switch (level) {
          GeoLevel.continente => s.continente,
          GeoLevel.pais => s.pais,
          GeoLevel.regiao => s.regiao,
          GeoLevel.estado => s.estado,
          GeoLevel.cidade => s.cidade,
        };
    bool matches(Source s) {
      for (final l in GeoLevel.values) {
        if (l.index >= level.index) break;
        final v = parent.valueOf(l);
        if (v == null) continue;
        final sv = switch (l) {
          GeoLevel.continente => s.continente,
          GeoLevel.pais => s.pais,
          GeoLevel.regiao => s.regiao,
          GeoLevel.estado => s.estado,
          GeoLevel.cidade => s.cidade,
        };
        if (sv != v) return false;
      }
      return true;
    }

    return sources.where((s) => s.ativo && matches(s)).map(value).nonNulls.toSet().toList()..sort();
  }

  @override
  Future<void> setActive(int id, bool active) async {
    sources = [for (final s in sources) s.id == id ? s.copyWith(ativo: active) : s];
  }

  @override
  Future<void> recordFetch(int id, {required bool ok, String? error, required DateTime at}) async => recorded[id] = ok;
}

class FakeArticleRepository implements ArticleRepository {
  final articles = <Article>[];
  final contents = <int, ArticleContent>{};
  final favoritesSet = <int>{};
  final savedCalls = <int>[];
  var _nextId = 1;

  Article add({String titulo = 'Título', String idioma = 'en', DateTime? publicado, String sourceName = 'Fonte', String? resumo, String url = ''}) {
    final a = Article(
      id: _nextId++,
      sourceId: 1,
      url: url.isEmpty ? 'https://x.test/$_nextId' : url,
      titulo: titulo,
      resumo: resumo,
      idioma: idioma,
      publicadoEm: publicado ?? DateTime(2026, 12, 10, 12),
      sourceName: sourceName,
      pais: 'Brasil',
    );
    articles.add(a);
    return a;
  }

  Article _withFav(Article a) => a.copyWith(favorito: favoritesSet.contains(a.id));

  @override
  Future<int> saveFeedItems(Source source, List<FeedItem> items, {required DateTime now, required Duration maxAge}) async {
    savedCalls.add(source.id);
    for (final i in items) {
      add(titulo: i.title, idioma: source.idioma, publicado: i.published ?? now, sourceName: source.nome);
    }
    return items.length;
  }

  @override
  Future<List<Article>> list(GeoFilter filter, {int limit = 300}) async =>
      (articles.map(_withFav).toList()..sort((a, b) => b.publicadoEm.compareTo(a.publicadoEm))).take(limit).toList();

  @override
  Future<Article?> byId(int id) async => articles.where((a) => a.id == id).map(_withFav).firstOrNull;

  @override
  Future<List<Article>> search(String query, {bool favoritesOnly = false, int limit = 200}) async {
    final q = titleKey(query);
    return articles
        .map(_withFav)
        .where((a) => titleKey('${a.titulo} ${a.tituloTraduzido ?? ''}').contains(q))
        .where((a) => !favoritesOnly || a.favorito)
        .toList();
  }

  @override
  Future<List<Article>> favorites() async => articles.map(_withFav).where((a) => a.favorito).toList();

  @override
  Future<void> setFavorite(int id, bool favorite) async => favorite ? favoritesSet.add(id) : favoritesSet.remove(id);

  @override
  Future<int> purgeOlderThan(DateTime cutoff) async {
    final before = articles.length;
    articles.removeWhere((a) => a.publicadoEm.isBefore(cutoff) && !favoritesSet.contains(a.id));
    return before - articles.length;
  }

  @override
  Future<ArticleContent?> content(int id) async => contents[id];

  @override
  Future<void> saveContent(int id, ArticleContent content) async => contents[id] = content;

  @override
  Future<void> updateImage(int id, String imageUrl) async {
    final i = articles.indexWhere((a) => a.id == id);
    if (i >= 0) articles[i] = articles[i].copyWith(imagemUrl: imageUrl);
  }
}

class FakeTranslationStore implements TranslationStore {
  final data = <String, String>{};
  @override
  Future<String?> get(int articleId, String field) async => data['$articleId/$field'];
  @override
  Future<Map<int, String>> getMany(List<int> articleIds, String field) async => {
        for (final id in articleIds)
          if (data['$id/$field'] != null) id: data['$id/$field']!,
      };
  @override
  Future<void> put(int articleId, String field, String text) async => data['$articleId/$field'] = text;
}

/// Loader controlável: atrasos, erros e contagem de concorrência.
class FakeFeedLoader implements FeedLoader {
  final delays = <int, Duration>{};
  final errors = <int, Object>{};
  final items = <int, List<FeedItem>>{};
  int running = 0;
  int maxRunning = 0;

  @override
  Future<List<FeedItem>> load(Source source) async {
    running++;
    if (running > maxRunning) maxRunning = running;
    try {
      await Future<void>.delayed(delays[source.id] ?? const Duration(milliseconds: 5));
      final error = errors[source.id];
      if (error != null) throw error;
      return items[source.id] ?? [FeedItem(title: 'Notícia de ${source.nome}', link: '${source.url}/1')];
    } finally {
      running--;
    }
  }
}

class FakeTranslator implements Translator {
  final ready = <String>{};
  final prepared = <String>[];
  final calls = <String>[];
  bool failPrepare = false;
  Completer<void>? prepareGate;

  @override
  bool supports(String language) => const {'en', 'es', 'fr', 'de', 'it'}.contains(language);

  @override
  Future<bool> isReady(String language) async => ready.contains(language);

  @override
  Future<void> prepare(String language) async {
    prepared.add(language);
    if (prepareGate != null) await prepareGate!.future;
    if (failPrepare) throw Exception('sem rede');
    ready.add(language);
  }

  @override
  Future<String> translate(String text, {required String from}) async {
    calls.add(text);
    return '[pt] $text';
  }
}
