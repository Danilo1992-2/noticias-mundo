import 'package:material_ui/material_ui.dart';

import '../common/article_list_contract.dart';
import 'article_card.dart';

/// Corpo das listas de busca e favoritos: carregando, vazio ou cards.
class ArticleListBody extends StatelessWidget {
  const ArticleListBody({
    super.key,
    required this.model,
    required this.onTap,
    required this.onFavorite,
    this.emptyIcon = Icons.search,
  });

  final ArticleListViewModel model;
  final ValueChanged<int> onTap;
  final ValueChanged<int> onFavorite;
  final IconData emptyIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (model.items.isEmpty) {
      if (model.loading) return const Center(child: CircularProgressIndicator());
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(emptyIcon, size: 56, color: theme.colorScheme.outline),
            const SizedBox(height: 12),
            Text(model.emptyMessage ?? '', textAlign: TextAlign.center),
          ]),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: model.items.length,
      itemBuilder: (context, index) {
        final vm = model.items[index];
        return ArticleCard(
          key: ValueKey(vm.id),
          vm: vm,
          onTap: () => onTap(vm.id),
          onFavorite: () => onFavorite(vm.id),
        );
      },
    );
  }
}
