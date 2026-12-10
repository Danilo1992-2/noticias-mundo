import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/domain/models/article.dart';
import 'package:mundonews/domain/services/translation_service.dart';
import 'package:mundonews/presentation/common/article_list_contract.dart';
import 'package:mundonews/presentation/favorites/favorites_presenter.dart';
import 'package:mundonews/presentation/search/search_presenter.dart';

import '../fakes.dart';

class CountingArticleRepository extends FakeArticleRepository {
  final queries = <String>[];
  @override
  Future<List<Article>> search(String query, {bool favoritesOnly = false, int limit = 200}) {
    queries.add(query);
    return super.search(query, favoritesOnly: favoritesOnly, limit: limit);
  }
}

class RecordingListView implements ArticleListView {
  final renders = <ArticleListViewModel>[];
  final opened = <int>[];
  ArticleListViewModel get last => renders.last;
  @override
  void render(ArticleListViewModel model) => renders.add(model);
  @override
  void openArticle(int articleId) => opened.add(articleId);
}

void main() {
  late CountingArticleRepository repo;
  late RecordingListView view;
  final clock = FakeClock(DateTime(2026, 12, 10, 13));

  setUp(() {
    repo = CountingArticleRepository();
    view = RecordingListView();
  });

  group('busca', () {
    SearchPresenter build({TranslationService? translation}) =>
        SearchPresenter(articles: repo, clock: clock, translation: translation, debounce: const Duration(milliseconds: 20))
          ..attach(view);

    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

    test('espera parar de digitar e busca uma vez só', () async {
      repo.add(titulo: 'Eleição em São Paulo', idioma: 'pt');
      repo.add(titulo: 'Futebol', idioma: 'pt');
      final p = build();
      for (final partial in ['s', 'sa', 'sao', 'sao p']) {
        p.queryChanged(partial);
      }
      await settle();
      expect(repo.queries, ['sao p']);
      expect(view.last.items.single.title, 'Eleição em São Paulo');
      expect(view.last.query, 'sao p');
    });

    test('menos de 2 letras não busca e explica', () async {
      final p = build();
      p.queryChanged('a');
      await settle();
      expect(repo.queries, isEmpty);
      expect(view.last.items, isEmpty);
      expect(view.last.emptyMessage, contains('2 letras'));
    });

    test('acha pelo título traduzido e diz quando não há resultado', () async {
      final a = repo.add(titulo: 'Floods in Spain');
      repo.articles[0] = a.copyWith(tituloTraduzido: 'Enchentes na Espanha');
      final p = build();
      p.queryChanged('enchentes');
      await p.submit();
      expect(view.last.items.single.title, 'Enchentes na Espanha');

      p.queryChanged('terremoto');
      await p.submit();
      expect(view.last.items, isEmpty);
      expect(view.last.emptyMessage, contains('"terremoto"'));
    });

    test('só favoritos: sem texto lista todos; com texto filtra', () async {
      final a = repo.add(titulo: 'Notícia A', idioma: 'pt');
      final b = repo.add(titulo: 'Notícia B', idioma: 'pt');
      repo.add(titulo: 'Notícia C', idioma: 'pt');
      await repo.setFavorite(a.id, true);
      await repo.setFavorite(b.id, true);
      final p = build();
      await p.setFavoritesOnly(true);
      expect(view.last.items.map((i) => i.id), unorderedEquals([a.id, b.id]));
      expect(view.last.favoritesOnly, isTrue);

      p.queryChanged('noticia b');
      await p.submit();
      expect(view.last.items.single.id, b.id);
    });

    test('traduz títulos pendentes dos resultados', () async {
      repo.add(titulo: 'Storm hits coast', idioma: 'en');
      final translator = FakeTranslator()..ready.add('en');
      final p = build(translation: TranslationService(translator, FakeTranslationStore(), clock: clock));
      p.queryChanged('storm');
      await p.submit();
      await pumpEventQueue();
      expect(view.last.items.single.title, '[pt] Storm hits coast');
    });

    test('favoritar atualiza o card e abrir delega à view', () async {
      final a = repo.add(titulo: 'Notícia', idioma: 'pt');
      final p = build();
      p.queryChanged('noticia');
      await p.submit();
      await p.toggleFavorite(a.id);
      expect(view.last.items.single.favorite, isTrue);
      expect(repo.favoritesSet, {a.id});
      p.articleTapped(a.id);
      expect(view.opened, [a.id]);
    });

    test('detach cancela a busca pendente', () async {
      final p = build();
      p.queryChanged('qualquer');
      p.detach();
      await settle();
      expect(repo.queries, isEmpty);
    });
  });

  group('favoritos', () {
    test('lista favoritos; desfavoritar mantém na tela até recarregar', () async {
      final a = repo.add(titulo: 'Guardada', idioma: 'pt');
      repo.add(titulo: 'Outra', idioma: 'pt');
      await repo.setFavorite(a.id, true);
      final p = FavoritesPresenter(articles: repo, clock: clock)..attach(view);
      await p.reload();
      expect(view.last.items.single.id, a.id);

      await p.toggleFavorite(a.id);
      expect(view.last.items.single.favorite, isFalse);

      await p.reload();
      expect(view.last.items, isEmpty);
      expect(view.last.emptyMessage, contains('Nenhum favorito'));
    });
  });
}
