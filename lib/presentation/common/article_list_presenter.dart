import 'dart:async';

import '../../domain/models/article.dart';
import '../../domain/ports.dart';
import '../../domain/repositories.dart';
import '../../domain/services/translation_service.dart';
import 'article_card_vm.dart';
import 'article_list_contract.dart';

/// Base das telas de busca e favoritos: carrega uma lista de matérias,
/// traduz os títulos pendentes e alterna favoritos.
abstract class ArticleListPresenter {
  ArticleListPresenter({required this.articles, this.clock = const SystemClock(), this.translation});

  final ArticleRepository articles;
  final Clock clock;
  final TranslationService? translation;

  ArticleListView? _view;
  List<Article> _items = const [];
  bool _loading = false;
  String? _emptyMessage;

  /// Incrementado a cada nova carga; descarta resultados antigos.
  int generation = 0;

  ArticleListViewModel get model => buildModel(
        items: [for (final a in _items) ArticleCardVm.from(a, clock.now())],
        loading: _loading,
        emptyMessage: _loading || _items.isNotEmpty ? null : _emptyMessage,
      );

  /// Monta o modelo da tela (a busca acrescenta o texto e o filtro).
  ArticleListViewModel buildModel({
    required List<ArticleCardVm> items,
    required bool loading,
    required String? emptyMessage,
  });

  /// Busca a lista atual; [emptyMessageFor] explica uma lista vazia.
  Future<List<Article>> fetch();
  String emptyMessageFor();

  void attach(ArticleListView view) {
    _view = view;
    view.render(model);
  }

  void detach() {
    _view = null;
    generation++;
  }

  /// Recarrega (ao abrir a tela e ao voltar de uma matéria).
  Future<void> reload() async {
    final gen = ++generation;
    _loading = true;
    emit();
    final list = await fetch();
    if (gen != generation) return;
    showItems(list);
  }

  /// Mostra [list] sem buscar de novo (a busca usa para resultados vazios).
  void showItems(List<Article> list) {
    _items = list;
    _loading = false;
    _emptyMessage = emptyMessageFor();
    emit();
    unawaited(_translateTitles(generation));
  }

  /// Alterna o favorito. A matéria desfavoritada continua na tela (dá para
  /// desfazer) e sai da lista de favoritos na próxima recarga.
  Future<void> toggleFavorite(int id) async {
    final i = _items.indexWhere((a) => a.id == id);
    if (i < 0) return;
    final favorite = !_items[i].favorito;
    await articles.setFavorite(id, favorite);
    final j = _items.indexWhere((a) => a.id == id);
    if (j < 0) return;
    _items = [..._items]..[j] = _items[j].copyWith(favorito: favorite);
    emit();
  }

  void articleTapped(int id) => _view?.openArticle(id);

  Future<void> _translateTitles(int gen) async {
    final t = translation;
    if (t == null || _items.isEmpty) return;
    await t.translateTitles(
      List.of(_items),
      isCancelled: () => gen != generation || _view == null,
      onTranslated: (id, text) {
        final i = _items.indexWhere((a) => a.id == id);
        if (i < 0) return;
        _items = [..._items]..[i] = _items[i].copyWith(tituloTraduzido: text);
        emit();
      },
    );
  }

  void emit() => _view?.render(model);
}
