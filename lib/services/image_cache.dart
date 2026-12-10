import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../core/task_pool.dart';
import '../data/net/http_fetcher.dart';
import '../domain/ports.dart';

/// Cache de imagens em disco, compartilhado pela lista e pelo modo leitura.
/// Imagens de matérias abertas são baixadas antecipadamente para leitura offline.
class AppImageCache implements ImagePrefetcher {
  static final manager = CacheManager(
    Config(
      'mundonews_imagens',
      stalePeriod: const Duration(days: 60),
      maxNrOfCacheObjects: 4000,
    ),
  );

  @override
  Future<void> prefetch(List<String> urls) async {
    await runPooled<String, void>(urls.toSet(), 3, (url) async {
      try {
        await manager.getSingleFile(url, headers: HttpFetcher.imageHeaders);
      } catch (_) {
        // Imagem indisponível: o leitor mostra um espaço reservado.
      }
    });
  }
}
