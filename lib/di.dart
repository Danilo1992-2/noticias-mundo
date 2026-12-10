import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'data/db/app_database.dart';
import 'data/db/source_seeder.dart';
import 'data/feeds/http_feed_loader.dart';
import 'data/reader/readability_extractor.dart';
import 'data/net/http_fetcher.dart';
import 'data/repositories/sqlite_article_repository.dart';
import 'data/repositories/sqlite_preferences_repository.dart';
import 'data/repositories/sqlite_source_repository.dart';
import 'domain/models/geo_filter.dart';
import 'domain/ports.dart';
import 'domain/repositories.dart';
import 'domain/services/article_loader.dart';
import 'domain/services/feed_refresher.dart';
import 'domain/services/translation_service.dart';
import 'presentation/app/app_presenter.dart';
import 'presentation/article/article_presenter.dart';
import 'presentation/favorites/favorites_presenter.dart';
import 'presentation/filter/filter_presenter.dart';
import 'presentation/home/home_presenter.dart';
import 'presentation/read_aloud/read_aloud_presenter.dart';
import 'presentation/search/search_presenter.dart';
import 'presentation/sources/sources_presenter.dart';
import 'services/flutter_tts_engine.dart';
import 'services/image_cache.dart';
import 'services/mlkit_translator.dart';
import 'services/url_launcher_link_opener.dart';
import 'services/webview_link_resolver.dart';

/// Raiz de composição: cria as implementações concretas e monta os presenters.
class AppDependencies {
  AppDependencies._({
    required this.db,
    required this.prefs,
    required this.sources,
    required this.articles,
    required this.translations,
    required this.fetcher,
    required this.images,
  }) : appPresenter = AppPresenter(prefs);

  static Future<AppDependencies> create() async {
    final db = await AppDatabase.open();
    final prefs = SqlitePreferencesRepository(db);
    await SourceSeeder(db, prefs).seed(await rootBundle.loadString('assets/sources.json'));
    return AppDependencies._(
      db: db,
      prefs: prefs,
      sources: SqliteSourceRepository(db),
      articles: SqliteArticleRepository(db),
      translations: SqliteTranslationStore(db),
      fetcher: HttpFetcher(),
      images: AppImageCache(),
    );
  }

  final Database db;
  final PreferencesRepository prefs;
  final SourceRepository sources;
  final ArticleRepository articles;
  final TranslationStore translations;
  final HttpFetcher fetcher;
  final ImagePrefetcher images;
  final AppPresenter appPresenter;
  final Clock clock = const SystemClock();

  late final FeedRefresher feedRefresher = FeedRefresher(
    loader: HttpFeedLoader(fetcher),
    articles: articles,
    sources: sources,
    clock: clock,
  );

  /// Troque [MlKitTranslator] por outra implementação de [Translator]
  /// (ex.: uma API) para mudar o motor de tradução.
  late final TranslationService translation = TranslationService(MlKitTranslator(), translations, clock: clock);

  final WebViewLinkResolver linkResolver = WebViewLinkResolver();

  late final ArticleLoader articleLoader = ArticleLoader(
    articles: articles,
    fetcher: fetcher,
    extractor: const ReadabilityExtractor(),
    images: images,
    resolver: linkResolver,
  );

  /// Troque [FlutterTtsEngine] por outra implementação de [SpeechEngine]
  /// (ex.: uma API de voz) para mudar o motor de leitura em voz alta.
  final SpeechEngine speech = FlutterTtsEngine();

  ArticlePresenter createArticlePresenter({void Function(List<String> texts)? onSpeechTextsChanged}) =>
      ArticlePresenter(
        articles: articles,
        loader: articleLoader,
        translation: translation,
        links: const UrlLauncherLinkOpener(),
        clock: clock,
        onSpeechTextsChanged: onSpeechTextsChanged,
      );

  ReadAloudPresenter createReadAloudPresenter() => ReadAloudPresenter(engine: speech, prefs: prefs);

  HomePresenter createHomePresenter() => HomePresenter(
        articles: articles,
        sources: sources,
        prefs: prefs,
        refresher: feedRefresher,
        clock: clock,
        translation: translation,
      );

  FilterPresenter createFilterPresenter(GeoFilter initial) => FilterPresenter(sources: sources, initial: initial);

  SearchPresenter createSearchPresenter() =>
      SearchPresenter(articles: articles, clock: clock, translation: translation);

  FavoritesPresenter createFavoritesPresenter() =>
      FavoritesPresenter(articles: articles, clock: clock, translation: translation);

  SourcesPresenter createSourcesPresenter() => SourcesPresenter(sources: sources, clock: clock);
}

class DependenciesScope extends InheritedWidget {
  const DependenciesScope({super.key, required this.deps, required super.child});

  final AppDependencies deps;

  static AppDependencies of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DependenciesScope>()!.deps;

  @override
  bool updateShouldNotify(DependenciesScope oldWidget) => false;
}
