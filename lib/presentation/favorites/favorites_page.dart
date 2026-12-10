import 'package:material_ui/material_ui.dart';

import '../../di.dart';
import '../article/article_page.dart';
import '../common/article_list_contract.dart';
import '../widgets/article_list_body.dart';
import 'favorites_presenter.dart';

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key});

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> implements ArticleListView {
  late final FavoritesPresenter _presenter = DependenciesScope.of(context).createFavoritesPresenter();
  ArticleListViewModel _model = const ArticleListViewModel(loading: true);

  @override
  void initState() {
    super.initState();
    _presenter.attach(this);
    _presenter.reload();
  }

  @override
  void dispose() {
    _presenter.detach();
    super.dispose();
  }

  @override
  void render(ArticleListViewModel model) {
    if (mounted) setState(() => _model = model);
  }

  @override
  Future<void> openArticle(int articleId) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ArticlePage(articleId: articleId)));
    await _presenter.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Favoritos')),
      body: RefreshIndicator(
        onRefresh: _presenter.reload,
        child: ArticleListBody(
          model: _model,
          emptyIcon: Icons.bookmark_outline,
          onTap: _presenter.articleTapped,
          onFavorite: _presenter.toggleFavorite,
        ),
      ),
    );
  }
}
