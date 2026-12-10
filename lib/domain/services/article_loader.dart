import 'dart:async';

import '../models/article.dart';
import '../models/article_content.dart';
import '../ports.dart';
import '../repositories.dart';

enum LoadStage { resolving, downloading, extracting }

/// Obtém a matéria completa: usa o cache do banco (leitura offline) ou
/// resolve o link (Google News), baixa a página, extrai o texto, salva e
/// baixa as imagens para o cache.
class ArticleLoader {
  ArticleLoader({
    required this._articles,
    required this._fetcher,
    required this._extractor,
    required this._images,
    this._resolver,
    this.timeout = const Duration(seconds: 25),
  });

  final ArticleRepository _articles;
  final PageFetcher _fetcher;
  final ContentExtractor _extractor;
  final ImagePrefetcher _images;
  final LinkResolver? _resolver;
  final Duration timeout;

  Future<ArticleContent> load(Article article, {void Function(LoadStage stage)? onStage, bool force = false}) async {
    if (!force) {
      final cached = await _articles.content(article.id);
      if (cached != null) return cached;
    }

    var url = article.url;
    final resolver = _resolver;
    if (resolver != null && resolver.handles(url)) {
      onStage?.call(LoadStage.resolving);
      final resolved = await resolver.resolve(url);
      if (resolved == null) {
        return const ArticleContent.failed('Não foi possível chegar ao endereço final pelo Google News.');
      }
      url = resolved;
    }

    onStage?.call(LoadStage.downloading);
    var content = await _fetchAndExtract(url, onStage);
    // HTML veio mas sem texto legível (ex.: montado por JavaScript): tenta a
    // versão alternativa que o próprio site indica (AMP). Bloqueio (403) e
    // paywall não entram aqui.
    final alternate = content.alternateUrl;
    if (content.status == ContentStatus.failed && alternate != null) {
      final second = await _fetchAndExtract(alternate, null);
      if (second.status != ContentStatus.failed) content = second;
    }

    if (content.status != ContentStatus.failed) {
      await _articles.saveContent(article.id, content);
      final lead = content.leadImage;
      if (article.imagemUrl == null && lead != null) await _articles.updateImage(article.id, lead);
      unawaited(_images.prefetch(content.imageUrls));
    }
    return content;
  }

  Future<ArticleContent> _fetchAndExtract(String url, void Function(LoadStage stage)? onStage) async {
    final FetchedPage page;
    try {
      page = await _fetcher.fetch(url, timeout: timeout);
    } on FetchException catch (e) {
      if (e.statusCode == 402) {
        return ArticleContent(status: ContentStatus.paywall, finalUrl: url, reason: 'Matéria exclusiva para assinantes.');
      }
      final refused = e.statusCode == 401 || e.statusCode == 403 || e.statusCode == 451;
      return ArticleContent.failed(
        refused ? 'O site recusou o acesso do app (${e.message}).' : 'Falha ao baixar a página: ${e.message}.',
        finalUrl: url,
      );
    } on TimeoutException {
      return ArticleContent.failed('A página demorou demais para responder.', finalUrl: url);
    }
    onStage?.call(LoadStage.extracting);
    try {
      return await _extractor.extract(page.body, page.finalUrl);
    } catch (_) {
      return ArticleContent.failed('Não foi possível ler esta página.', finalUrl: page.finalUrl.toString());
    }
  }
}
