// Testa feeds candidatos antes de incluí-los no sources.json: lê o feed com o
// parser do app e extrai as 4 primeiras matérias (com o fallback AMP).
//   dart run tool/check_candidates.dart <url-do-feed> [<url-do-feed> ...]

import 'dart:async';
import 'dart:io';
import 'package:mundonews/data/feeds/feed_parser.dart';
import 'package:mundonews/data/net/http_fetcher.dart';
import 'package:mundonews/data/reader/readability_extractor.dart';
import 'package:mundonews/domain/ports.dart';

Future<String> check(HttpFetcher f, String url) async {
  final out = StringBuffer();
  try {
    final feed = await f.fetchFeed(url).timeout(const Duration(seconds: 20));
    final items = const FeedParser().parse(feed.body, feed.finalUrl);
    final withImg = items.where((i) => i.imageUrl != null).length;
    out.write('feed ok items=${items.length} img=$withImg newest=${items.isEmpty ? '-' : items.first.published}');
    final res = <String>[];
    for (final item in items.take(4)) {
      try {
        final page = await f.fetch(item.link).timeout(const Duration(seconds: 25));
        var c = extractArticle(page.body, page.finalUrl);
        if (c.status.name == 'failed' && c.alternateUrl != null) {
          final p2 = await f.fetch(c.alternateUrl!);
          final c2 = extractArticle(p2.body, p2.finalUrl);
          if (c2.status.name != 'failed') c = c2;
        }
        res.add('${c.status.name}:${c.textLength}');
      } on FetchException catch (e) {
        res.add('http${e.statusCode ?? '?'}');
      } on TimeoutException {
        res.add('timeout');
      }
    }
    out.write('\n     artigos: ${res.join(' ')}');
  } on Object catch (e) {
    out.write('FEED FALHOU: $e');
  }
  return '$url\n     $out';
}

Future<void> main(List<String> args) async {
  final f = HttpFetcher();
  final results = await Future.wait(args.map((u) => check(f, u)));
  results.forEach(stdout.writeln);
  f.close();
}
