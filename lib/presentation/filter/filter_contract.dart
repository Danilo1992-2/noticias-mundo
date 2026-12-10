import '../../domain/models/geo_filter.dart';

class FilterOptionVm {
  const FilterOptionVm({required this.value, required this.label});
  final String value;

  /// Texto do chip (países ganham bandeira).
  final String label;
}

class FilterLevelVm {
  const FilterLevelVm({required this.level, required this.options, this.selected});
  final GeoLevel level;
  final List<FilterOptionVm> options;
  final String? selected;

  String get title => level.label;
}

class FilterViewModel {
  const FilterViewModel({
    this.levels = const [],
    this.label = 'Mundo',
    this.isWorld = true,
    this.sourceCount,
    this.loading = true,
  });

  /// Níveis visíveis, em cascata; o último é o próximo a escolher.
  final List<FilterLevelVm> levels;

  /// Seleção atual completa, ex.: "América do Sul › Brasil › Nordeste".
  final String label;
  final bool isWorld;

  /// Quantas fontes ativas serão carregadas com a seleção atual.
  final int? sourceCount;
  final bool loading;

  String get sourceCountLabel => switch (sourceCount) {
        null => '',
        0 => 'Nenhuma fonte ativa aqui',
        1 => '1 fonte',
        final n => '$n fontes',
      };
}

abstract interface class FilterView {
  void renderFilter(FilterViewModel model);
}
