import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/domain/ports.dart';
import 'package:mundonews/domain/services/feed_refresher.dart';

import '../fakes.dart';

void main() {
  test('respeita o limite de concorrência', () async {
    final loader = FakeFeedLoader();
    final list = [for (var i = 1; i <= 20; i++) source(i)];
    for (final s in list) {
      loader.delays[s.id] = const Duration(milliseconds: 20);
    }
    final refresher = FeedRefresher(
      loader: loader,
      articles: FakeArticleRepository(),
      sources: FakeSourceRepository(list),
      concurrency: 4,
    );
    final report = await refresher.refresh(list);
    expect(loader.maxRunning, 4);
    expect(report.ok, 20);
  });

  test('feed lento estoura o timeout sem travar os demais', () async {
    final loader = FakeFeedLoader();
    final list = [source(1), source(2), source(3)];
    loader.delays[2] = const Duration(seconds: 5);
    final repo = FakeArticleRepository();
    final refresher = FeedRefresher(
      loader: loader,
      articles: repo,
      sources: FakeSourceRepository(list),
      timeout: const Duration(milliseconds: 100),
    );
    final progress = <int>[];
    final sw = Stopwatch()..start();
    final report = await refresher.refresh(list, onProgress: (p) => progress.add(p.done));
    expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
    expect(report.failures.single.source.id, 2);
    expect(report.failures.single.message, contains('Tempo esgotado'));
    expect(repo.savedCalls..sort(), [1, 3]);
    expect(progress, [1, 2, 3]);
  });

  test('exceções viram mensagens amigáveis', () async {
    final loader = FakeFeedLoader()
      ..errors[1] = const FetchException('HTTP 404')
      ..errors[2] = StateError('boom');
    final list = [source(1), source(2)];
    final refresher = FeedRefresher(loader: loader, articles: FakeArticleRepository(), sources: FakeSourceRepository(list));
    final report = await refresher.refresh(list);
    expect(report.failures.map((f) => f.message), containsAll(['HTTP 404', contains('boom')]));
  });
}
