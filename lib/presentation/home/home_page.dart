import 'package:material_ui/material_ui.dart';

import '../../di.dart';
import '../app/app_presenter.dart';
import '../article/article_page.dart';
import '../favorites/favorites_page.dart';
import '../filter/filter_sheet.dart';
import '../search/search_page.dart';
import '../sources/sources_page.dart';
import '../widgets/article_card.dart';
import 'home_contract.dart';
import 'home_presenter.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> implements HomeView {
  late final AppDependencies _deps = DependenciesScope.of(context);
  late final HomePresenter _presenter = _deps.createHomePresenter();
  HomeViewModel _model = const HomeViewModel();

  @override
  void initState() {
    super.initState();
    _presenter.attach(this);
    _presenter.start();
  }

  @override
  void dispose() {
    _presenter.detach();
    super.dispose();
  }

  // ---- HomeView ----

  @override
  void render(HomeViewModel model) {
    if (mounted) setState(() => _model = model);
  }

  @override
  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Future<void> openArticle(int articleId) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ArticlePage(articleId: articleId)));
    await _presenter.reload();
  }

  // ---- UI ----

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('MundoNews', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _openFilter,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.place_outlined, size: 14, color: theme.colorScheme.primary),
                const SizedBox(width: 2),
                Flexible(
                  child: Text(
                    _model.filterLabel,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary),
                  ),
                ),
                Icon(Icons.arrow_drop_down, size: 18, color: theme.colorScheme.primary),
              ]),
            ),
          ],
        ),
        actions: [
          IconButton(tooltip: 'Buscar', icon: const Icon(Icons.search), onPressed: _openSearch),
          IconButton(tooltip: 'Favoritos', icon: const Icon(Icons.bookmarks_outlined), onPressed: _openFavorites),
          PopupMenuButton<Object>(
            tooltip: 'Mais opções',
            onSelected: (value) {
              if (value is ThemeChoice) _deps.appPresenter.setTheme(value);
              if (value == _sourcesMenu) _openSources();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: _sourcesMenu,
                child: ListTile(leading: Icon(Icons.rss_feed), title: Text('Fontes'), contentPadding: EdgeInsets.zero),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem<Object>(enabled: false, height: 32, child: Text('Tema')),
              for (final c in ThemeChoice.values)
                CheckedPopupMenuItem(value: c, checked: _deps.appPresenter.theme == c, child: Text(c.label)),
            ],
          ),
        ],
        bottom: _model.refreshing
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  value: _model.progressTotal == 0 ? null : _model.progressDone / _model.progressTotal,
                ),
              )
            : null,
      ),
      body: RefreshIndicator(
        onRefresh: _presenter.refresh,
        child: _body(theme),
      ),
    );
  }

  Widget _body(ThemeData theme) {
    if (_model.loading) return const Center(child: CircularProgressIndicator());
    final notice = _model.notice;
    if (_model.items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (notice != null) _Notice(text: notice),
          SizedBox(
            height: 420,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: _model.refreshing
                    ? Text('Carregando ${_model.progressDone}/${_model.progressTotal} fontes…')
                    : Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.public, size: 56, color: theme.colorScheme.outline),
                        const SizedBox(height: 12),
                        Text(_model.emptyMessage ?? '', textAlign: TextAlign.center),
                      ]),
              ),
            ),
          ),
        ],
      );
    }
    final offset = notice == null ? 0 : 1;
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: _model.items.length + offset,
      itemBuilder: (context, index) {
        if (index < offset) return _Notice(text: notice!);
        final vm = _model.items[index - offset];
        return ArticleCard(
          key: ValueKey(vm.id),
          vm: vm,
          large: index - offset == 0,
          onTap: () => _presenter.articleTapped(vm.id),
          onFavorite: () => _presenter.toggleFavorite(vm.id),
        );
      },
    );
  }

  Future<void> _openFilter() async {
    final selected = await showFilterSheet(context, _presenter.filter);
    if (selected != null) await _presenter.applyFilter(selected);
  }

  Future<void> _openSearch() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SearchPage()));
    await _presenter.reload();
  }

  Future<void> _openFavorites() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FavoritesPage()));
    await _presenter.reload();
  }

  Future<void> _openSources() async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const SourcesPage()));
    // Fonte ativada/desativada: busca de novo para o filtro atual.
    if (changed ?? false) {
      await _presenter.refresh();
    } else {
      await _presenter.reload();
    }
  }
}

const _sourcesMenu = 'fontes';

class _Notice extends StatelessWidget {
  const _Notice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: scheme.onSecondaryContainer),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: TextStyle(color: scheme.onSecondaryContainer))),
      ]),
    );
  }
}
