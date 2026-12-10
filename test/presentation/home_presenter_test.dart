import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/domain/models/geo_filter.dart';
import 'package:mundonews/domain/ports.dart';
import 'package:mundonews/domain/repositories.dart';
import 'package:mundonews/domain/services/feed_refresher.dart';
import 'package:mundonews/domain/services/translation_service.dart';
import 'package:mundonews/presentation/home/home_contract.dart';
import 'package:mundonews/presentation/home/home_presenter.dart';

import '../fakes.dart';

class RecordingHomeView implements HomeView {
  final renders = <HomeViewModel>[];
  final messages = <String>[];
  final opened = <int>[];
  HomeViewModel get last => renders.last;

  @override
  void render(HomeViewModel model) => renders.add(model);
  @override
  void showMessage(String message) => messages.add(message);
  @override
  void openArticle(int articleId) => opened.add(articleId);
}

void main() {
  late FakeArticleRepository articles;
  late FakeSourceRepository sources;
  late FakePrefs prefs;
  late FakeFeedLoader loader;
  late FakeClock clock;
  late RecordingHomeView view;

  HomePresenter build({TranslationService? translation}) {
    final refresher = FeedRefresher(loader: loader, articles: articles, sources: sources, clock: clock);
    final p = HomePresenter(
        articles: articles, sources: sources, prefs: prefs, refresher: refresher, clock: clock, translation: translation);
    p.attach(view);
    return p;
  }

  setUp(() {
    articles = FakeArticleRepository();
    sources = FakeSourceRepository([source(1), source(2), source(3, pais: 'Chile')]);
    prefs = FakePrefs();
    loader = FakeFeedLoader();
    clock = FakeClock(DateTime(2026, 12, 10, 12));
    view = RecordingHomeView();
  });

  test('start sem atualização prévia carrega feeds e mostra a lista ordenada', () async {
    final p = build();
    await p.start();
    expect(loader.maxRunning, greaterThan(0));
    expect(view.last.refreshing, isFalse);
    expect(view.last.items, hasLength(3));
    expect(view.last.filterLabel, 'Mundo');
    expect(prefs.values.keys.any((k) => k.startsWith('ultima_atualizacao')), isTrue);
  });

  test('start recente não baixa feeds de novo', () async {
    prefs.values[PrefKeys.lastRefresh(GeoFilter.world)] =
        clock.now().subtract(const Duration(minutes: 5)).millisecondsSinceEpoch.toString();
    articles.add(titulo: 'Já salva');
    final p = build();
    await p.start();
    expect(loader.maxRunning, 0);
    expect(view.last.items.single.title, 'Já salva');
  });

  test('fonte com erro não impede as outras e gera aviso', () async {
    loader.errors[2] = const FetchException('HTTP 403');
    final p = build();
    await p.refresh();
    expect(view.last.items, hasLength(2));
    expect(view.messages.single, contains('1 de 3 fontes falharam'));
    expect(sources.recorded, {1: true, 2: false, 3: true});
  });

  test('lembra o filtro e carrega só as fontes dele', () async {
    final p = build();
    final chile = GeoFilter.world.select(GeoLevel.continente, 'América do Sul').select(GeoLevel.pais, 'Chile');
    await p.applyFilter(chile);
    expect(prefs.values[PrefKeys.filter], chile.toJson());
    expect(articles.savedCalls, [3]);
    expect(view.last.filterLabel, 'América do Sul › Chile');

    final again = build();
    await again.start();
    expect(again.filter, chile);
  });

  test('favoritar atualiza o card e o repositório', () async {
    prefs.values[PrefKeys.lastRefresh(GeoFilter.world)] = clock.now().millisecondsSinceEpoch.toString();
    final a = articles.add(titulo: 'A');
    final p = build();
    await p.start();
    await p.toggleFavorite(a.id);
    expect(articles.favoritesSet, {a.id});
    expect(view.last.items.single.favorite, isTrue);
  });

  test('expurga matérias não favoritas com mais de 7 dias', () async {
    prefs.values[PrefKeys.lastRefresh(GeoFilter.world)] = clock.now().millisecondsSinceEpoch.toString();
    final old = articles.add(titulo: 'Velha', publicado: clock.now().subtract(const Duration(days: 8)));
    final oldFav = articles.add(titulo: 'Velha favorita', publicado: clock.now().subtract(const Duration(days: 9)));
    articles.favoritesSet.add(oldFav.id);
    final p = build();
    await p.start();
    final ids = articles.articles.map((a) => a.id);
    expect(ids, isNot(contains(old.id)));
    expect(ids, contains(oldFav.id));
  });

  test('toque no card pede à view para abrir a matéria', () {
    final p = build();
    p.articleTapped(42);
    expect(view.opened, [42]);
  });

  group('tradução de títulos', () {
    late FakeTranslator translator;
    late FakeTranslationStore store;

    setUp(() {
      translator = FakeTranslator();
      store = FakeTranslationStore();
      prefs.values[PrefKeys.lastRefresh(GeoFilter.world)] = clock.now().millisecondsSinceEpoch.toString();
    });

    test('mostra original e depois o título traduzido', () async {
      articles
        ..add(titulo: 'Hello world', idioma: 'en')
        ..add(titulo: 'Olá mundo', idioma: 'pt', publicado: DateTime(2026, 12, 10, 11));
      final p = build(translation: TranslationService(translator, store, clock: clock));
      await p.start();
      final first = view.renders.firstWhere((m) => m.items.isNotEmpty);
      expect(first.items.first.title, 'Hello world');
      expect(first.items.first.awaitingTranslation, isTrue);
      await pumpEventQueue();
      expect(view.last.items.first.title, '[pt] Hello world');
      expect(view.last.items.first.awaitingTranslation, isFalse);
      expect(view.last.items.last.title, 'Olá mundo');
    });

    test('aviso durante o download do modelo e limpeza no fim', () async {
      translator.prepareGate = Completer<void>();
      articles.add(titulo: 'Hola', idioma: 'es');
      final p = build(translation: TranslationService(translator, store, clock: clock));
      await p.start();
      await pumpEventQueue();
      expect(view.last.notice, contains('espanhol'));
      translator.prepareGate!.complete();
      await pumpEventQueue();
      expect(view.last.notice, isNull);
      expect(view.last.items.single.title, '[pt] Hola');
    });

    test('falha no download avisa e mantém o original', () async {
      translator.failPrepare = true;
      articles.add(titulo: 'Hallo', idioma: 'de');
      final p = build(translation: TranslationService(translator, store, clock: clock));
      await p.start();
      await pumpEventQueue();
      expect(view.messages.single, contains('alemão'));
      expect(view.last.items.single.title, 'Hallo');
    });
  });
}
