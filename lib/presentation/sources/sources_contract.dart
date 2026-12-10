class SourceItemVm {
  const SourceItemVm({
    required this.id,
    required this.name,
    required this.details,
    required this.active,
    required this.status,
    this.hasError = false,
    this.note,
  });

  final int id;
  final String name;

  /// Ex.: "Recife · PE · português · agregador".
  final String details;
  final bool active;

  /// Ex.: "Atualizada há 2 h", "Erro: HTTP 404", "Ainda não atualizada".
  final String status;
  final bool hasError;

  /// Observação do sources.json (ex.: por que foi desativada e o substituto).
  final String? note;
}

class SourceSectionVm {
  const SourceSectionVm({required this.title, required this.items});
  final String title;
  final List<SourceItemVm> items;
}

class SourcesViewModel {
  const SourcesViewModel({
    this.sections = const [],
    this.loading = true,
    this.total = 0,
    this.activeCount = 0,
    this.errorCount = 0,
    this.onlyErrors = false,
  });

  final List<SourceSectionVm> sections;
  final bool loading;
  final int total;
  final int activeCount;

  /// Fontes ativas cuja última atualização falhou.
  final int errorCount;
  final bool onlyErrors;

  String get summary {
    final errors = errorCount == 0 ? '' : ' · $errorCount com erro';
    return '$activeCount de $total ativas$errors';
  }
}

abstract interface class SourcesView {
  void render(SourcesViewModel model);
}
