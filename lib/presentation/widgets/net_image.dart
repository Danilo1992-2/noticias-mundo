import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/net/http_fetcher.dart';
import '../../services/image_cache.dart';

/// Imagem da rede com cache em disco (funciona offline depois de baixada).
class NetImage extends StatelessWidget {
  const NetImage(this.url, {super.key, this.fit = BoxFit.cover, this.memCacheWidth, this.height});

  final String url;
  final BoxFit fit;
  final int? memCacheWidth;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CachedNetworkImage(
      imageUrl: url,
      cacheManager: AppImageCache.manager,
      httpHeaders: HttpFetcher.imageHeaders,
      fit: fit,
      height: height,
      memCacheWidth: memCacheWidth,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, _) => ColoredBox(color: scheme.surfaceContainerHighest),
      errorWidget: (_, _, _) => ColoredBox(
        color: scheme.surfaceContainerHighest,
        child: Center(child: Icon(Icons.image_not_supported_outlined, color: scheme.outline)),
      ),
    );
  }
}
