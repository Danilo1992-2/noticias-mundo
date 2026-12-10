// Abre a matéria mais recente de cada veículo e mostra o resultado da
// extração (modo leitura). Links do Google News são ignorados aqui, pois
// dependem da WebView do aparelho.
//
//   dart run tool/check_articles.dart                 # todos os veículos ativos
//   dart run tool/check_articles.dart BBC "El País"   # só os que contêm esses nomes
import 'dart:convert';
import 'dart:io';

import 'package:mundonews/core/task_pool.dart';
import 'package:mundonews/data/feeds/feed_parser.dart';
import 'package:mundonews/data/net/http_fetcher.dart';
import 'package:mundonews/data/reader/readability_extractor.dart';
import 'package:mundonews/domain/models/article_content.dart';

Future<void> main(List<String> args) async {
  final sources = (jsonDecode(File('assets/sources.json').readAsStringSync()) as List)
      .cast<Map<String, dynamic>>()
      .where((s) => s['ativo'] != false && s['tipo'] == 'veiculo')
      .where((s) => args.isEmpty || args.any((a) => (s['nome'] as String).toLowerCase().contains(a.toLowerCase())))
      .toList();
  final fetcher = HttpFetcher();
  const parser = FeedParser();
  final counts = <String, int>{};

  await runPooled<Map<String, dynamic>, void>(sources, 6, (s) async {
    final name = s['nome'] as String;
    String status;
    try {
      final feed = await fetcher.fetchFeed(s['url'] as String);
      final item = parser.parse(feed.body, feed.finalUrl).first;
      final page = await fetcher.fetch(item.link);
      var c = extractArticle(page.body, page.finalUrl);
      var via = '';
      final alt = c.alternateUrl;
      if (c.status == ContentStatus.failed && alt != null) {
        final altPage = await fetcher.fetch(alt);
        final second = extractArticle(altPage.body, altPage.finalUrl);
        if (second.status != ContentStatus.failed) {
          c = second;
          via = ' (AMP)';
        }
      }
      final paragraphs = c.blocks.where((b) => b.type == BlockType.paragraph).toList();
      final images = c.blocks.where((b) => b.type == BlockType.image).length + (c.leadImage == null ? 0 : 1);
      status = c.status.name;
      final label = '$name$via';
      final first = paragraphs.isEmpty ? (c.reason ?? '') : paragraphs.first.text!;
      stdout.writeln('${status.padRight(7)} ${label.padRight(34)} par=${paragraphs.length.toString().padLeft(3)} '
          'chars=${c.textLength.toString().padLeft(6)} img=$images  «${first.length > 90 ? first.substring(0, 90) : first}»');
    } catch (e) {
      status = 'erro';
      stdout.writeln('erro    ${name.padRight(34)} $e');
    }
    counts[status] = (counts[status] ?? 0) + 1;
  });
  fetcher.close();
  stdout.writeln('\n$counts');
}
