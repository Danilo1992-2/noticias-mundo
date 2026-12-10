import 'package:material_ui/material_ui.dart';

import '../../di.dart';
import '../article/article_page.dart';
import '../common/article_list_contract.dart';
import '../widgets/article_list_body.dart';
import 'search_presenter.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> implements ArticleListView {
  late final SearchPresenter _presenter = DependenciesScope.of(context).createSearchPresenter();
  final _controller = TextEditingController();
  ArticleListViewModel _model = const ArticleListViewModel();

  @override
  void initState() {
    super.initState();
    _presenter.attach(this);
    _presenter.reload();
  }

  @override
  void dispose() {
    _presenter.detach();
    _controller.dispose();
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
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(hintText: 'Buscar nos títulos', border: InputBorder.none),
          onChanged: (text) {
            _presenter.queryChanged(text);
            setState(() {}); // mostra/esconde o botão de limpar
          },
          onSubmitted: (_) => _presenter.submit(),
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Limpar',
              icon: const Icon(Icons.close),
              onPressed: () {
                _controller.clear();
                _presenter.queryChanged('');
                _presenter.submit();
                setState(() {});
              },
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                avatar: const Icon(Icons.bookmark_outline, size: 18),
                label: const Text('Só favoritos'),
                selected: _model.favoritesOnly,
                onSelected: _presenter.setFavoritesOnly,
              ),
            ),
          ),
        ),
      ),
      body: ArticleListBody(
        model: _model,
        onTap: _presenter.articleTapped,
        onFavorite: _presenter.toggleFavorite,
      ),
    );
  }
}
