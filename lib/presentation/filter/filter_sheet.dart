import 'package:material_ui/material_ui.dart';

import '../../di.dart';
import '../../domain/models/geo_filter.dart';
import 'filter_contract.dart';
import 'filter_presenter.dart';

/// Abre a escolha de local; retorna o filtro escolhido ou null se cancelado.
Future<GeoFilter?> showFilterSheet(BuildContext context, GeoFilter current) => showModalBottomSheet<GeoFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => FilterSheet(initial: current),
    );

class FilterSheet extends StatefulWidget {
  const FilterSheet({super.key, required this.initial});
  final GeoFilter initial;

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> implements FilterView {
  late final FilterPresenter _presenter = DependenciesScope.of(context).createFilterPresenter(widget.initial);
  FilterViewModel _model = const FilterViewModel();

  @override
  void initState() {
    super.initState();
    _presenter.attach(this);
    _presenter.start();
  }

  @override
  void dispose() {
    _presenter.detach();
    super.dispose();
  }

  @override
  void renderFilter(FilterViewModel model) {
    if (mounted) setState(() => _model = model);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Escolha o local', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            _model.label,
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.primary),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ChoiceChip(
                  avatar: const Icon(Icons.public, size: 18),
                  label: const Text('Mundo (veículos nacionais e internacionais)'),
                  selected: _model.isWorld,
                  onSelected: (_) => _presenter.clear(),
                ),
                for (final level in _model.levels) _Level(level: level, onSelect: _presenter.select),
              ]),
            ),
          ),
          const Divider(height: 24),
          Row(children: [
            if (_model.loading)
              const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
            else
              Icon(Icons.rss_feed, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _model.sourceCountLabel,
                style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _model.loading || (_model.sourceCount ?? 0) == 0
                  ? null
                  : () => Navigator.of(context).pop(_presenter.draft),
              child: const Text('Aplicar'),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _Level extends StatelessWidget {
  const _Level({required this.level, required this.onSelect});
  final FilterLevelVm level;
  final Future<void> Function(GeoLevel level, String value) onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(level.title, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final o in level.options)
            ChoiceChip(
              label: Text(o.label),
              selected: o.value == level.selected,
              onSelected: (_) => onSelect(level.level, o.value),
            ),
        ]),
      ]),
    );
  }
}
