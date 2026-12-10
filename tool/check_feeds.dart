// Testa todos os feeds de assets/sources.json com o mesmo cliente HTTP e o
// mesmo parser do app.
//
//   dart run tool/check_feeds.dart            # só fontes ativas
//   dart run tool/check_feeds.dart --todas    # inclui as desativadas
import 'dart:convert';
import 'dart:io';

import 'package:mundonews/core/task_pool.dart';
import 'package:mundonews/data/feeds/feed_parser.dart';
import 'package:mundonews/data/net/http_fetcher.dart';

Future<void> main(List<String> args) async {
  final all = args.contains('--todas');
  final sources = (jsonDecode(File('assets/sources.json').readAsStringSync()) as List)
      .cast<Map<String, dynamic>>()
      .where((s) => all || s['ativo'] != false)
      .toList();
  final fetcher = HttpFetcher();
  const parser = FeedParser();
  final now = DateTime.now();
  final failures = <String>[];
  final warnings = <String>[];

  await runPooled<Map<String, dynamic>, void>(sources, 8, (s) async {
    final name = s['nome'] as String;
    try {
      final page = await fetcher.fetchFeed(s['url'] as String);
      final items = parser.parse(page.body, page.finalUrl);
      if (items.isEmpty) {
        failures.add('$name: feed sem itens');
        return;
      }
      final dated = items.where((i) => i.published != null).toList();
      final newest = dated.isEmpty ? null : dated.map((i) => i.published!).reduce((a, b) => a.isAfter(b) ? a : b);
      final images = items.where((i) => i.imageUrl != null).length;
      final age = newest == null ? null : now.difference(newest).inHours;
      stdout.writeln('ok   ${name.padRight(36)} itens=${items.length.toString().padLeft(3)} '
          'imagens=${images.toString().padLeft(3)} mais_recente=${age == null ? 'sem data' : 'há ${age}h'}');
      if (newest == null) warnings.add('$name: itens sem data');
      if (age != null && age > 72) warnings.add('$name: sem novidades há ${age}h');
    } catch (e) {
      failures.add('$name: $e  (${s['url']})');
    }
  });
  fetcher.close();

  stdout.writeln('\n${sources.length - failures.length}/${sources.length} feeds OK');
  if (warnings.isNotEmpty) stdout.writeln('\nAvisos:\n  ${warnings.join('\n  ')}');
  if (failures.isNotEmpty) stdout.writeln('\nFalhas:\n  ${failures.join('\n  ')}');
  exit(failures.isEmpty ? 0 : 1);
}
