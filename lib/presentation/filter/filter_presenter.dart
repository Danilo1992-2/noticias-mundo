import '../../core/text_utils.dart';
import '../../domain/models/geo_filter.dart';
import '../../domain/repositories.dart';
import '../common/countries.dart';
import 'filter_contract.dart';

/// Filtro em cascata: continente > país > região > estado > cidade.
///
/// Cada nível só aparece depois que o anterior foi escolhido, com as opções
/// que existem nas fontes ativas. Níveis sem nenhuma opção (ex.: país sem
/// regiões cadastradas) são pulados.
class FilterPresenter {
  FilterPresenter({required this._sources, required GeoFilter initial}) : _draft = initial;

  final SourceRepository _sources;
  GeoFilter _draft;
  FilterView? _view;
  FilterViewModel _model = const FilterViewModel();
  int _generation = 0;

  /// Seleção que será aplicada ao confirmar.
  GeoFilter get draft => _draft;
  FilterViewModel get model => _model;

  void attach(FilterView view) {
    _view = view;
    view.renderFilter(_model);
  }

  void detach() {
    _view = null;
    _generation++;
  }

  Future<void> start() => _rebuild();

  /// Escolhe [value] em [level]; tocar de novo no mesmo valor desmarca.
  Future<void> select(GeoLevel level, String value) {
    final again = _draft.valueOf(level) == value;
    _draft = _draft.select(level, again ? null : value);
    return _rebuild();
  }

  /// Volta para "Mundo".
  Future<void> clear() {
    _draft = GeoFilter.world;
    return _rebuild();
  }

  Future<void> _rebuild() async {
    final gen = ++_generation;
    _emit(FilterViewModel(
      levels: _model.levels,
      label: _draft.fullLabel,
      isWorld: _draft.isWorld,
      sourceCount: _model.sourceCount,
      loading: true,
    ));

    final levels = <FilterLevelVm>[];
    for (final level in GeoLevel.values) {
      if (levels.isNotEmpty && levels.last.selected == null) break;
      final options = [...await _sources.optionsFor(level, _draft)];
      if (gen != _generation) return;
      final selected = _draft.valueOf(level);
      // Valor salvo que sumiu das opções (fontes desativadas) continua visível.
      if (selected != null && !options.contains(selected)) options.add(selected);
      if (options.isEmpty) continue;
      // O SQLite ordena "África" depois de "Oceania"; aqui os acentos não contam.
      options.sort((a, b) => titleKey(a).compareTo(titleKey(b)));
      levels.add(FilterLevelVm(
        level: level,
        selected: selected,
        options: [for (final o in options) FilterOptionVm(value: o, label: _label(level, o))],
      ));
    }

    final count = (await _sources.activeFor(_draft)).length;
    if (gen != _generation) return;
    _emit(FilterViewModel(
      levels: levels,
      label: _draft.fullLabel,
      isWorld: _draft.isWorld,
      sourceCount: count,
      loading: false,
    ));
  }

  static String _label(GeoLevel level, String value) {
    if (level != GeoLevel.pais) return value;
    final flag = flagOf(value);
    return flag.isEmpty ? value : '$flag $value';
  }

  void _emit(FilterViewModel model) {
    _model = model;
    _view?.renderFilter(model);
  }
}
