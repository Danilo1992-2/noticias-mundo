import 'package:material_ui/material_ui.dart';

import '../common/article_card_vm.dart';
import 'net_image.dart';

/// Card de matéria. [large] mostra a imagem em destaque (primeiro item).
class ArticleCard extends StatelessWidget {
  const ArticleCard({super.key, required this.vm, required this.onTap, required this.onFavorite, this.large = false});

  final ArticleCardVm vm;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasImage = vm.imageUrl != null;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: InkWell(
        onTap: onTap,
        child: large && hasImage ? _large(theme) : _compact(theme),
      ),
    );
  }

  Widget _large(ThemeData theme) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(aspectRatio: 16 / 9, child: NetImage(vm.imageUrl!, memCacheWidth: 1080)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SourceLine(vm: vm),
                const SizedBox(height: 6),
                _Title(vm: vm, style: theme.textTheme.titleLarge),
                _Footer(vm: vm, onFavorite: onFavorite),
              ],
            ),
          ),
        ],
      );

  Widget _compact(ThemeData theme) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SourceLine(vm: vm),
                  const SizedBox(height: 4),
                  _Title(vm: vm, style: theme.textTheme.titleMedium),
                  _Footer(vm: vm, onFavorite: onFavorite),
                ],
              ),
            ),
            if (vm.imageUrl != null)
              Padding(
                padding: const EdgeInsets.only(left: 8, right: 8, bottom: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(width: 96, height: 96, child: NetImage(vm.imageUrl!, memCacheWidth: 300)),
                ),
              ),
          ],
        ),
      );
}

class _SourceLine extends StatelessWidget {
  const _SourceLine({required this.vm});
  final ArticleCardVm vm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text.rich(
      TextSpan(children: [
        TextSpan(
          text: vm.source,
          style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w700),
        ),
        if (vm.via != null) TextSpan(text: '  ${vm.via}', style: TextStyle(color: theme.colorScheme.outline)),
      ]),
      style: theme.textTheme.labelMedium,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.vm, this.style});
  final ArticleCardVm vm;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text(
      vm.title,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: style?.copyWith(
        fontWeight: FontWeight.w600,
        height: 1.25,
        color: vm.awaitingTranslation ? scheme.onSurfaceVariant : null,
        fontStyle: vm.awaitingTranslation ? FontStyle.italic : null,
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.vm, required this.onFavorite});
  final ArticleCardVm vm;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Row(
      children: [
        Expanded(
          child: Text(
            [if (vm.place.isNotEmpty) vm.place, vm.date].join('  ·  '),
            style: muted,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (vm.awaitingTranslation && vm.languageTag != null)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text(vm.languageTag!, style: muted?.copyWith(fontWeight: FontWeight.w700)),
          ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: vm.favorite ? 'Remover dos favoritos' : 'Favoritar',
          icon: Icon(vm.favorite ? Icons.bookmark : Icons.bookmark_border, size: 20),
          color: vm.favorite ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
          onPressed: onFavorite,
        ),
      ],
    );
  }
}
