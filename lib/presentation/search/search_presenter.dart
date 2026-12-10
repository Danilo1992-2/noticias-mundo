import 'dart:async';

import '../../domain/models/article.dart';
import '../common/article_card_vm.dart';
import '../common/article_list_contract.dart';
import '../common/article_list_presenter.dart';

/// Busca por palavra nos títulos (originais e traduzidos), com opção de
/// procurar só nos favoritos. Espera o usuário parar de digitar.
class SearchPresenter extends ArticleListPresenter {
  SearchPresenter({
    required super.articles,
    super.clock,
    super.translation,
    this.debounce = const Duration(milliseconds: 350),
  });

  static const minLength = 2;

  final Duration debounce;
  String _query = '';
  bool _favoritesOnly = false;
  Timer? _timer;

  @override
  ArticleListViewModel buildModel({
    required List<ArticleCardVm> items,
    required bool loading,
    required String? emptyMessage,
  }) =>
      ArticleListViewModel(
        items: items,
        loading: loading,
        emptyMessage: emptyMessage,
        query: _query,
        favoritesOnly: _favoritesOnly,
      );

  void queryChanged(String query) {
    if (query == _query) return;
    _query = query;
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(reload()));
  }

  /// Enter no teclado: busca já, sem esperar.
  Future<void> submit() {
    _timer?.cancel();
    return reload();
  }

  Future<void> setFavoritesOnly(bool value) {
    _favoritesOnly = value;
    _timer?.cancel();
    return reload();
  }

  @override
  Future<List<Article>> fetch() async {
    final q = _query.trim();
    if (q.length < minLength) return _favoritesOnly ? articles.favorites() : const [];
    return articles.search(q, favoritesOnly: _favoritesOnly);
  }

  @override
  String emptyMessageFor() {
    final q = _query.trim();
    if (q.length < minLength) {
      return _favoritesOnly ? 'Nenhum favorito ainda.' : 'Digite ao menos $minLength letras para buscar nos títulos.';
    }
    return _favoritesOnly ? 'Nenhum favorito com "$q".' : 'Nada encontrado para "$q" nas matérias dos últimos 7 dias.';
  }

  @override
  void detach() {
    _timer?.cancel();
    super.detach();
  }
}
