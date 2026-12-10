import 'models/article.dart';
import 'models/article_content.dart';
import 'models/feed_item.dart';
import 'models/geo_filter.dart';
import 'models/source.dart';

abstract interface class SourceRepository {
  Future<List<Source>> all();

  /// Fontes ativas do filtro. Em "Mundo" (filtro vazio), só os veículos de
  /// alcance nacional/internacional, para não baixar ~130 feeds de uma vez.
  Future<List<Source>> activeFor(GeoFilter filter);

  /// Valores distintos de [level] entre as fontes ativas dentro de [parent].
  Future<List<String>> optionsFor(GeoLevel level, GeoFilter parent);

  Future<void> setActive(int id, bool active);

  Future<void> recordFetch(int id, {required bool ok, String? error, required DateTime at});
}

abstract interface class ArticleRepository {
  /// Grava itens novos ignorando duplicados (mesma URL canônica ou mesmo título)
  /// e itens mais velhos que [maxAge]. Retorna quantos foram inseridos.
  Future<int> saveFeedItems(Source source, List<FeedItem> items,
      {required DateTime now, required Duration maxAge});

  Future<List<Article>> list(GeoFilter filter, {int limit = 300});

  Future<Article?> byId(int id);

  Future<List<Article>> search(String query, {bool favoritesOnly = false, int limit = 200});

  Future<List<Article>> favorites();

  Future<void> setFavorite(int id, bool favorite);

  /// Apaga matérias não favoritas publicadas antes de [cutoff].
  Future<int> purgeOlderThan(DateTime cutoff);

  Future<ArticleContent?> content(int id);

  Future<void> saveContent(int id, ArticleContent content);

  Future<void> updateImage(int id, String imageUrl);
}

/// Cache de traduções por matéria e campo ("titulo", "resumo", "conteudo").
abstract interface class TranslationStore {
  Future<String?> get(int articleId, String field);
  Future<Map<int, String>> getMany(List<int> articleIds, String field);
  Future<void> put(int articleId, String field, String text);
}

abstract interface class PreferencesRepository {
  Future<String?> get(String key);
  Future<void> set(String key, String? value);
}

abstract final class PrefKeys {
  static const filter = 'filtro';
  static const ttsSpeed = 'tts_velocidade';
  static const theme = 'tema';
  static const sourcesHash = 'fontes_hash';
  static String lastRefresh(GeoFilter f) => 'ultima_atualizacao:${f.key}';
}
