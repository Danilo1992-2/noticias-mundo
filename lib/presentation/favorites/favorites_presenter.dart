import '../../domain/models/article.dart';
import '../common/article_card_vm.dart';
import '../common/article_list_contract.dart';
import '../common/article_list_presenter.dart';

/// Matérias favoritas: não expiram e ficam disponíveis offline se já
/// foram abertas.
class FavoritesPresenter extends ArticleListPresenter {
  FavoritesPresenter({required super.articles, super.clock, super.translation});

  @override
  ArticleListViewModel buildModel({
    required List<ArticleCardVm> items,
    required bool loading,
    required String? emptyMessage,
  }) =>
      ArticleListViewModel(items: items, loading: loading, emptyMessage: emptyMessage, favoritesOnly: true);

  @override
  Future<List<Article>> fetch() => articles.favorites();

  @override
  String emptyMessageFor() =>
      'Nenhum favorito ainda. Toque no marcador de uma matéria para guardá-la aqui; '
      'favoritos não expiram e, depois de abertos, ficam disponíveis offline.';
}
