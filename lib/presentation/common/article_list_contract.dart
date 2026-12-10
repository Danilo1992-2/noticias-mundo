import 'article_card_vm.dart';

/// Lista simples de matérias (busca e favoritos).
class ArticleListViewModel {
  const ArticleListViewModel({
    this.items = const [],
    this.loading = false,
    this.emptyMessage,
    this.query = '',
    this.favoritesOnly = false,
  });

  final List<ArticleCardVm> items;
  final bool loading;
  final String? emptyMessage;

  /// Só na busca.
  final String query;
  final bool favoritesOnly;
}

abstract interface class ArticleListView {
  void render(ArticleListViewModel model);
  void openArticle(int articleId);
}
