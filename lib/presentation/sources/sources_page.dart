import 'package:material_ui/material_ui.dart';

import '../../di.dart';
import 'sources_contract.dart';
import 'sources_presenter.dart';

/// Fontes por país, com liga/desliga e o resultado da última atualização.
/// Ao sair, devolve `true` se alguma fonte foi ativada/desativada.
class SourcesPage extends StatefulWidget {
  const SourcesPage({super.key});

  @override
  State<SourcesPage> createState() => _SourcesPageState();
}

class _SourcesPageState extends State<SourcesPage> implements SourcesView {
  late final SourcesPresenter _presenter = DependenciesScope.of(context).createSourcesPresenter();
  SourcesViewModel _model = const SourcesViewModel();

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
  void render(SourcesViewModel model) {
    if (mounted) setState(() => _model = model);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = <Object>[
      for (final section in _model.sections) ...[section.title, ...section.items],
    ];
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_presenter.changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Fontes'),
            if (!_model.loading)
              Text(
                _model.summary,
                style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
          ]),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    onChanged: _presenter.setQuery,
                    decoration: const InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Nome, país ou cidade',
                      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(28))),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text('Com erro (${_model.errorCount})'),
                  selected: _model.onlyErrors,
                  onSelected: _model.errorCount == 0 && !_model.onlyErrors ? null : _presenter.setOnlyErrors,
                ),
              ]),
            ),
          ),
        ),
        body: _model.loading
            ? const Center(child: CircularProgressIndicator())
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  if (row is String) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                      child: Text(row, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    );
                  }
                  final item = row as SourceItemVm;
                  return _SourceTile(item: item, onToggle: () => _presenter.toggle(item.id));
                },
              ),
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.item, required this.onToggle});
  final SourceItemVm item;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final small = theme.textTheme.bodySmall;
    return ListTile(
      onTap: onToggle,
      title: Text(item.name, style: TextStyle(color: item.active ? null : scheme.onSurfaceVariant)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(item.details, style: small),
        if (item.active || item.hasError)
          Text(
            item.status,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: small?.copyWith(color: item.hasError ? scheme.error : scheme.onSurfaceVariant),
          ),
        if (item.note != null)
          Text(item.note!, style: small?.copyWith(fontStyle: FontStyle.italic, color: scheme.onSurfaceVariant)),
      ]),
      trailing: Switch(value: item.active, onChanged: (_) => onToggle()),
    );
  }
}
