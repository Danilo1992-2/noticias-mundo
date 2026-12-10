import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/domain/models/article_content.dart';
import 'package:mundonews/domain/ports.dart';
import 'package:mundonews/domain/services/article_loader.dart';
import 'package:mundonews/domain/services/translation_service.dart';
import 'package:mundonews/presentation/article/article_contract.dart';
import 'package:mundonews/presentation/article/article_presenter.dart';

import '../fakes.dart';

class FakeFetcher implements PageFetcher {
  final calls = <String>[];
  Object? error;
  String body = '<html></html>';
  String? redirectTo;

  @override
  Future<FetchedPage> fetch(String url, {Duration timeout = const Duration(seconds: 20)}) async {
    calls.add(url);
    if (error != null) throw error!;
    return FetchedPage(finalUrl: Uri.parse(redirectTo ?? url), body: body);
  }
}

class FakeExtractor implements ContentExtractor {
  ArticleContent result = const ArticleContent(status: ContentStatus.ok, blocks: [
    ContentBlock.paragraph('First paragraph.'),
    ContentBlock.image('https://img.test/1.jpg', caption: 'A caption'),
    ContentBlock.heading('Section'),
    ContentBlock.paragraph('Second paragraph.'),
  ], leadImage: 'https://img.test/lead.jpg');

  /// Resultado específico por URL da página; as demais usam [result].
  final byUrl = <String, ArticleContent>{};

  @override
  Future<ArticleContent> extract(String html, Uri pageUrl) async {
    final r = byUrl[pageUrl.toString()] ?? result;
    return ArticleContent(
      status: r.status,
      blocks: r.blocks,
      leadImage: r.leadImage,
      reason: r.reason,
      finalUrl: pageUrl.toString(),
      alternateUrl: r.alternateUrl,
    );
  }
}

class FakeResolver implements LinkResolver {
  String? answer = 'https://publisher.test/real';
  final calls = <String>[];
  @override
  bool handles(String url) => url.contains('news.google.com');
  @override
  Future<String?> resolve(String url) async {
    calls.add(url);
    return answer;
  }
}

class FakeImages implements ImagePrefetcher {
  final urls = <String>[];
  @override
  Future<void> prefetch(List<String> urls) async => this.urls.addAll(urls);
}

class FakeLinks implements LinkOpener {
  final opened = <String>[];
  bool result = true;
  @override
  Future<bool> open(String url) async {
    opened.add(url);
    return result;
  }
}

class RecordingArticleView implements ArticleView {
  final renders = <ArticleViewModel>[];
  final messages = <String>[];
  ArticleViewModel get last => renders.last;
  @override
  void render(ArticleViewModel model) => renders.add(model);
  @override
  void showMessage(String message) => messages.add(message);
}

void main() {
  late FakeArticleRepository repo;
  late FakeFetcher fetcher;
  late FakeExtractor extractor;
  late FakeResolver resolver;
  late FakeImages images;
  late FakeLinks links;
  late FakeTranslator translator;
  late TranslationService translation;
  late RecordingArticleView view;
  late List<List<String>> speechUpdates;

  ArticleLoader loader() => ArticleLoader(articles: repo, fetcher: fetcher, extractor: extractor, images: images, resolver: resolver);

  ArticlePresenter build() {
    final p = ArticlePresenter(
      articles: repo,
      loader: loader(),
      translation: translation,
      links: links,
      clock: FakeClock(DateTime(2026, 12, 10, 13)),
      onSpeechTextsChanged: speechUpdates.add,
    );
    p.attach(view);
    return p;
  }

  setUp(() {
    repo = FakeArticleRepository();
    fetcher = FakeFetcher();
    extractor = FakeExtractor();
    resolver = FakeResolver();
    images = FakeImages();
    links = FakeLinks();
    translator = FakeTranslator();
    translation = TranslationService(translator, FakeTranslationStore());
    view = RecordingArticleView();
    speechUpdates = [];
  });

  group('ArticleLoader', () {
    test('usa o conteúdo salvo sem acessar a rede (offline)', () async {
      final a = repo.add();
      repo.contents[a.id] = const ArticleContent(status: ContentStatus.ok, blocks: [ContentBlock.paragraph('salvo')]);
      final c = await loader().load(a);
      expect(c.blocks.single.text, 'salvo');
      expect(fetcher.calls, isEmpty);
    });

    test('resolve Google News, salva, atualiza imagem e baixa imagens para o cache', () async {
      final a = repo.add(url: 'https://news.google.com/rss/articles/XYZ?oc=5');
      final stages = <LoadStage>[];
      final c = await loader().load(a, onStage: stages.add);
      expect(stages, [LoadStage.resolving, LoadStage.downloading, LoadStage.extracting]);
      expect(fetcher.calls, ['https://publisher.test/real']);
      expect(c.finalUrl, 'https://publisher.test/real');
      expect(repo.contents[a.id], isNotNull);
      expect((await repo.byId(a.id))!.imagemUrl, 'https://img.test/lead.jpg');
      await pumpEventQueue();
      expect(images.urls, ['https://img.test/lead.jpg', 'https://img.test/1.jpg']);
    });

    test('falha ao resolver ou baixar não salva e explica o motivo', () async {
      resolver.answer = null;
      final g = repo.add(url: 'https://news.google.com/rss/articles/XYZ');
      expect((await loader().load(g)).status, ContentStatus.failed);

      fetcher.error = const FetchException('HTTP 403', statusCode: 403);
      final a = repo.add(url: 'https://site.test/a');
      final c = await loader().load(a);
      expect(c.status, ContentStatus.failed);
      expect(c.reason, contains('recusou'));
      expect(repo.contents, isEmpty);
    });

    test('HTTP 402 vira paywall (e fica salvo para não baixar de novo)', () async {
      fetcher.error = const FetchException('HTTP 402', statusCode: 402);
      final a = repo.add(url: 'https://paper.test/a');
      final c = await loader().load(a);
      expect(c.status, ContentStatus.paywall);
      expect(c.blocks, isEmpty);
      expect(repo.contents[a.id]?.status, ContentStatus.paywall);
    });

    test('sem texto legível, tenta a versão AMP indicada pela página', () async {
      extractor.byUrl['https://site.test/a'] = const ArticleContent.failed('sem texto', alternateUrl: 'https://site.test/amp/a');
      final a = repo.add(url: 'https://site.test/a');
      final c = await loader().load(a);
      expect(fetcher.calls, ['https://site.test/a', 'https://site.test/amp/a']);
      expect(c.status, ContentStatus.ok);
      expect(c.finalUrl, 'https://site.test/amp/a');
      expect(repo.contents[a.id], isNotNull);
    });

    test('se a versão AMP também falha, mantém o motivo da página original', () async {
      extractor.byUrl['https://site.test/a'] = const ArticleContent.failed('motivo original', alternateUrl: 'https://site.test/amp/a');
      extractor.byUrl['https://site.test/amp/a'] = const ArticleContent.failed('motivo amp');
      final a = repo.add(url: 'https://site.test/a');
      final c = await loader().load(a);
      expect(c.status, ContentStatus.failed);
      expect(c.reason, 'motivo original');
      expect(repo.contents, isEmpty);
    });

    test('bloqueio (403) não tenta caminhos alternativos', () async {
      fetcher.error = const FetchException('HTTP 403', statusCode: 403);
      final a = repo.add(url: 'https://site.test/a');
      await loader().load(a);
      expect(fetcher.calls, ['https://site.test/a']);
    });
  });

  test('traduz título e blocos; leitor em voz recebe os textos só no fim', () async {
    final a = repo.add(titulo: 'Big news', idioma: 'en');
    final p = build();
    await p.start(a.id);
    final m = view.last;
    expect(m.status, ArticleStatus.ready);
    expect(m.title, '[pt] Big news');
    expect(m.blocks.map((b) => b.text), ['[pt] First paragraph.', '[pt] A caption', '[pt] Section', '[pt] Second paragraph.']);
    expect(m.blocks.every((b) => !b.pending), isTrue);
    expect(m.translationLabel, 'Traduzido automaticamente do inglês');
    expect(m.speechTexts, ['[pt] Big news', '[pt] First paragraph.', '[pt] Section', '[pt] Second paragraph.']);
    expect(m.blocks.map((b) => b.speechIndex), [1, null, 2, 3]);
    expect(speechUpdates.last, m.speechTexts);
    expect(speechUpdates.where((s) => s.isNotEmpty), hasLength(1));
    expect(m.leadImage, 'https://img.test/lead.jpg');

    p.toggleOriginal();
    expect(view.last.title, 'Big news');
    expect(view.last.blocks.first.text, 'First paragraph.');
    expect(view.last.showingOriginal, isTrue);
  });

  test('matéria em português não é traduzida e não mostra "ver original"', () async {
    final a = repo.add(titulo: 'Notícia', idioma: 'pt');
    final p = build();
    await p.start(a.id);
    expect(translator.calls, isEmpty);
    expect(view.last.canShowOriginal, isFalse);
    expect(view.last.translationLabel, isNull);
    expect(view.last.speechTexts.first, 'Notícia');
  });

  test('paywall mostra o resumo traduzido e abre o site pela URL final', () async {
    extractor.result = const ArticleContent(status: ContentStatus.paywall, reason: 'Matéria exclusiva para assinantes.');
    fetcher.redirectTo = 'https://paper.test/final';
    final a = repo.add(titulo: 'Paid', idioma: 'en', resumo: 'Short summary', url: 'https://paper.test/a');
    final p = build();
    await p.start(a.id);
    expect(view.last.status, ArticleStatus.paywall);
    expect(view.last.summary, '[pt] Short summary');
    expect(view.last.blocks, isEmpty);
    expect(view.last.speechTexts, ['[pt] Paid', '[pt] Short summary']);
    await p.openInBrowser();
    expect(links.opened, ['https://paper.test/final']);
  });

  test('falha com nova tentativa bem-sucedida', () async {
    fetcher.error = const FetchException('Sem conexão');
    final a = repo.add(titulo: 'Olá', idioma: 'pt', resumo: 'Resumo');
    final p = build();
    await p.start(a.id);
    expect(view.last.status, ArticleStatus.failed);
    expect(view.last.summary, 'Resumo');
    fetcher.error = null;
    await p.retry();
    expect(view.last.status, ArticleStatus.ready);
  });

  test('favoritar e falha ao abrir o navegador', () async {
    final a = repo.add(idioma: 'pt');
    links.result = false;
    final p = build();
    await p.start(a.id);
    await p.toggleFavorite();
    expect(repo.favoritesSet, {a.id});
    expect(view.last.favorite, isTrue);
    await p.openInBrowser();
    expect(view.messages.last, contains('navegador'));
  });
}
