import 'dart:isolate';

import '../../domain/models/feed_item.dart';
import '../../domain/models/source.dart';
import '../../domain/ports.dart';
import '../net/http_fetcher.dart';
import 'feed_parser.dart';

/// Baixa o feed pela rede e interpreta o XML em um isolate separado,
/// para feeds grandes não travarem a interface.
class HttpFeedLoader implements FeedLoader {
  HttpFeedLoader(this._fetcher, {this._parser = const FeedParser()});

  final HttpFetcher _fetcher;
  final FeedParser _parser;

  @override
  Future<List<FeedItem>> load(Source source) async {
    final page = await _fetcher.fetchFeed(source.url);
    final parser = _parser;
    final body = page.body;
    final uri = page.finalUrl;
    try {
      return await Isolate.run(() => parser.parse(body, uri));
    } on FeedParseException catch (e) {
      throw FetchException(e.toString());
    }
  }
}
