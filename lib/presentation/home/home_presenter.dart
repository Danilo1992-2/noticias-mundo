import 'dart:async';

import '../../core/languages.dart';
import '../../domain/models/article.dart';
import '../../domain/models/geo_filter.dart';
import '../../domain/ports.dart';
import '../../domain/repositories.dart';
import '../../domain/services/feed_refresher.dart';
import '../../domain/services/translation_service.dart';
import '../common/article_card_vm.dart';
import 'home_contract.dart';

/// Lógica da tela inicial. Dart puro: não importa Flutter.
class HomePresenter {
  HomePresenter({
    required this._articles,
    required this._sources,
    required this._prefs,
    required this._refresher,
    this._clock = const SystemClock(),
    this._translation,
    this.autoRefreshAfter = const Duration(minutes: 15),
    this.retention = const Duration(days: 7),
  });

  final ArticleRepository _articles;
  final SourceRepository _sources;
  final PreferencesRepository _prefs;
  final FeedRefresher _refresher;
  final Clock _clock;
  final TranslationService? _translation;
  final Duration autoRefreshAfter;
  final Duration retention;

  HomeView? _view;
  HomeViewModel _model = const HomeViewModel();
  GeoFilter _filter = GeoFilter.world;
  List<Article> _items = const [];

  /// Incrementado quando o filtro muda; descarta resultados de trabalho antigo.
  int _generation = 0;
  int? _refreshingGeneration;

  StreamSubscription<ModelEvent>? _modelEvents;
  bool _translating = false;
  bool _translateAgain = false;

  GeoFilter get filter => _filter;
  HomeViewModel get model => _model;

  void attach(HomeView view) {
    _view = view;
    _modelEvents ??= _translation?.modelEvents.listen(_onModelEvent);
    view.render(_model);
  }

  void detach() {
    _view = null;
    _generation++;
    _modelEvents?.cancel();
    _modelEvents = null;
  }

  Future<void> start() async {
    _filter = GeoFilter.fromJson(await _prefs.get(PrefKeys.filter));
    _emit(_model.copyWith(filterLabel: _filter.label));
    await _articles.purgeOlderThan(_clock.now().subtract(retention));
    await _loadList(_generation);
    if (await _isStale()) await refresh();
  }

  Future<void> applyFilter(GeoFilter filter) async {
    if (filter == _filter) return;
    _filter = filter;
    final gen = ++_generation;
    await _prefs.set(PrefKeys.filter, filter.toJson());
    _items = const [];
    _emit(HomeViewModel(filterLabel: filter.label, loading: true));
    await _loadList(gen);
    if (gen == _generation && await _isStale()) await refresh();
  }

  Future<void> refresh() async {
    final gen = _generation;
    if (_refreshingGeneration == gen) return;
    _refreshingGeneration = gen;
    try {
      final filter = _filter;
      final sources = await _sources.activeFor(filter);
      if (sources.isEmpty) {
        _emit(_model.copyWith(
          loading: false,
          emptyMessage: () => 'Nenhuma fonte ativa para "${filter.fullLabel}". Escolha outro local ou ative fontes.',
        ));
        return;
      }
      _emit(_model.copyWith(refreshing: true, progressDone: 0, progressTotal: sources.length));
      var lastReload = DateTime.fromMillisecondsSinceEpoch(0);
      final report = await _refresher.refresh(sources, onProgress: (p) {
        if (gen != _generation) return;
        _emit(_model.copyWith(progressDone: p.done));
        final now = _clock.now();
        if (now.difference(lastReload) > const Duration(milliseconds: 1500)) {
          lastReload = now;
          unawaited(_loadList(gen));
        }
      });
      await _prefs.set(PrefKeys.lastRefresh(filter), _clock.now().millisecondsSinceEpoch.toString());
      if (gen != _generation) return;
      await _loadList(gen);
      _emit(_model.copyWith(refreshing: false));
      if (report.failures.isNotEmpty) {
        _view?.showMessage('${report.failures.length} de ${report.total} fontes falharam. Detalhes em Fontes.');
      }
    } finally {
      if (_refreshingGeneration == gen) _refreshingGeneration = null;
      if (gen == _generation && _model.refreshing) _emit(_model.copyWith(refreshing: false));
    }
  }

  Future<void> toggleFavorite(int id) async {
    final index = _items.indexWhere((a) => a.id == id);
    if (index < 0) return;
    final article = _items[index];
    await _articles.setFavorite(id, !article.favorito);
    _items = [..._items]..[index] = article.copyWith(favorito: !article.favorito);
    _emitItems();
  }

  void articleTapped(int id) => _view?.openArticle(id);

  /// Chamado ao voltar de outra tela (favoritos/traduções podem ter mudado).
  Future<void> reload() => _loadList(_generation);

  Future<void> _loadList(int gen) async {
    final list = await _articles.list(_filter);
    if (gen != _generation) return;
    _items = list;
    _emitItems();
    unawaited(_translateTitles());
  }

  /// Traduz os títulos pendentes em segundo plano, atualizando a lista aos poucos.
  Future<void> _translateTitles() async {
    final translation = _translation;
    if (translation == null) return;
    if (_translating) {
      _translateAgain = true;
      return;
    }
    _translating = true;
    try {
      do {
        _translateAgain = false;
        final gen = _generation;
        var lastEmit = _clock.now();
        await translation.translateTitles(
          List.of(_items),
          isCancelled: () => gen != _generation || _view == null,
          onTranslated: (id, text) {
            final i = _items.indexWhere((a) => a.id == id);
            if (i < 0) return;
            _items = [..._items]..[i] = _items[i].copyWith(tituloTraduzido: text);
            final now = _clock.now();
            if (now.difference(lastEmit) > const Duration(milliseconds: 400)) {
              lastEmit = now;
              _emitItems();
            }
          },
        );
        if (gen == _generation) _emitItems();
      } while (_translateAgain && _view != null);
    } finally {
      _translating = false;
    }
  }

  void _onModelEvent(ModelEvent event) {
    final name = languageName(event.language);
    switch (event.type) {
      case ModelEventType.downloading:
        _emit(_model.copyWith(notice: () => 'Baixando o modelo de tradução do $name (só na primeira vez)…'));
      case ModelEventType.ready:
        _emit(_model.copyWith(notice: () => null));
      case ModelEventType.failed:
        _emit(_model.copyWith(notice: () => null));
        _view?.showMessage('Não foi possível baixar o modelo de $name. Os títulos ficam no original por enquanto.');
    }
  }

  void _emitItems() {
    final now = _clock.now();
    _emit(_model.copyWith(
      loading: false,
      items: [for (final a in _items) ArticleCardVm.from(a, now)],
      emptyMessage: () => _items.isEmpty
          ? (_refreshingGeneration == _generation
              ? null
              : 'Nenhuma matéria dos últimos 7 dias. Puxe para atualizar.')
          : null,
    ));
  }

  Future<bool> _isStale() async {
    final raw = await _prefs.get(PrefKeys.lastRefresh(_filter));
    final last = int.tryParse(raw ?? '');
    if (last == null) return true;
    return _clock.now().difference(DateTime.fromMillisecondsSinceEpoch(last)) > autoRefreshAfter;
  }

  void _emit(HomeViewModel model) {
    _model = model;
    _view?.render(model);
  }
}
