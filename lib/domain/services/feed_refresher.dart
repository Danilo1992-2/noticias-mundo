import 'dart:async';

import '../../core/task_pool.dart';
import '../models/source.dart';
import '../ports.dart';
import '../repositories.dart';

class RefreshProgress {
  const RefreshProgress({required this.done, required this.total, required this.newArticles});
  final int done;
  final int total;
  final int newArticles;
}

class SourceFailure {
  const SourceFailure(this.source, this.message);
  final Source source;
  final String message;
}

class RefreshReport {
  const RefreshReport({required this.total, required this.failures, required this.newArticles});
  final int total;
  final List<SourceFailure> failures;
  final int newArticles;
  int get ok => total - failures.length;
}

/// Atualiza vários feeds em paralelo com limite de concorrência e timeout.
/// Cada feed é isolado: erro ou demora em um não afeta os outros.
class FeedRefresher {
  FeedRefresher({
    required this._loader,
    required this._articles,
    required this._sources,
    this._clock = const SystemClock(),
    this.concurrency = 6,
    this.timeout = const Duration(seconds: 15),
    this.maxAge = const Duration(days: 7),
  });

  final FeedLoader _loader;
  final ArticleRepository _articles;
  final SourceRepository _sources;
  final Clock _clock;
  final int concurrency;
  final Duration timeout;
  final Duration maxAge;

  Future<RefreshReport> refresh(
    List<Source> sources, {
    void Function(RefreshProgress progress)? onProgress,
  }) async {
    var done = 0;
    var newArticles = 0;
    final failures = <SourceFailure>[];

    await runPooled<Source, void>(sources, concurrency, (source) async {
      try {
        final items = await _loader.load(source).timeout(timeout);
        newArticles += await _articles.saveFeedItems(source, items, now: _clock.now(), maxAge: maxAge);
        await _record(source, ok: true);
      } catch (e) {
        final message = describeError(e, timeout);
        failures.add(SourceFailure(source, message));
        await _record(source, ok: false, error: message);
      }
      done++;
      onProgress?.call(RefreshProgress(done: done, total: sources.length, newArticles: newArticles));
    });

    return RefreshReport(total: sources.length, failures: failures, newArticles: newArticles);
  }

  Future<void> _record(Source source, {required bool ok, String? error}) async {
    try {
      await _sources.recordFetch(source.id, ok: ok, error: error, at: _clock.now());
    } catch (_) {
      // Falha ao registrar status não deve derrubar a atualização.
    }
  }

  static String describeError(Object e, Duration timeout) {
    if (e is TimeoutException) return 'Tempo esgotado (${timeout.inSeconds} s)';
    if (e is FetchException) return e.message;
    final text = e.toString();
    return text.length > 160 ? '${text.substring(0, 160)}…' : text;
  }
}
