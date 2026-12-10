import '../../core/languages.dart';
import '../../core/relative_time.dart';
import '../../core/text_utils.dart';
import '../../domain/models/source.dart';
import '../../domain/ports.dart';
import '../../domain/repositories.dart';
import '../common/countries.dart';
import 'sources_contract.dart';

/// Lista de fontes por país: ativa/desativa e mostra o resultado da última
/// atualização de cada feed.
class SourcesPresenter {
  SourcesPresenter({required this._sources, this._clock = const SystemClock()});

  final SourceRepository _sources;
  final Clock _clock;

  SourcesView? _view;
  List<Source> _all = const [];
  bool _loading = true;
  String _query = '';
  bool _onlyErrors = false;

  /// Alguma fonte foi ativada/desativada (a tela inicial deve atualizar).
  bool changed = false;

  void attach(SourcesView view) {
    _view = view;
    view.render(model);
  }

  void detach() => _view = null;

  Future<void> start() async {
    _all = await _sources.all();
    _loading = false;
    _emit();
  }

  void setQuery(String query) {
    _query = query;
    _emit();
  }

  void setOnlyErrors(bool value) {
    _onlyErrors = value;
    _emit();
  }

  Future<void> toggle(int id) async {
    final i = _all.indexWhere((s) => s.id == id);
    if (i < 0) return;
    final active = !_all[i].ativo;
    await _sources.setActive(id, active);
    _all = [..._all]..[i] = _all[i].copyWith(ativo: active);
    changed = true;
    _emit();
  }

  SourcesViewModel get model {
    final q = titleKey(_query);
    final visible = _all.where((s) {
      if (_onlyErrors && !_failed(s)) return false;
      if (q.isEmpty) return true;
      final haystack = titleKey([s.nome, s.pais, s.estado, s.cidade, s.regiao, s.continente].nonNulls.join(' '));
      return haystack.contains(q);
    });

    final byCountry = <String, List<Source>>{};
    for (final s in visible) {
      byCountry.putIfAbsent(s.pais ?? '', () => []).add(s);
    }
    final countries = byCountry.keys.toList()
      ..sort((a, b) {
        // Brasil primeiro, depois ordem alfabética; sem país por último.
        int rank(String c) => c == 'Brasil' ? 0 : (c.isEmpty ? 2 : 1);
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : titleKey(a).compareTo(titleKey(b));
      });

    final now = _clock.now();
    return SourcesViewModel(
      loading: _loading,
      total: _all.length,
      activeCount: _all.where((s) => s.ativo).length,
      errorCount: _all.where(_failed).length,
      onlyErrors: _onlyErrors,
      sections: [
        for (final country in countries)
          SourceSectionVm(
            title: country.isEmpty ? 'Sem país' : '${flagOf(country)} $country'.trim(),
            items: [
              for (final s in byCountry[country]!..sort(_bySpecificity)) _item(s, now),
            ],
          ),
      ],
    );
  }

  static bool _failed(Source s) => s.ativo && s.ultimoStatus == FetchStatus.error;

  /// Nacionais antes das locais; depois por nome.
  static int _bySpecificity(Source a, Source b) {
    int depth(Source s) => [s.regiao, s.estado, s.cidade].nonNulls.length;
    final d = depth(a).compareTo(depth(b));
    return d != 0 ? d : titleKey(a.nome).compareTo(titleKey(b.nome));
  }

  SourceItemVm _item(Source s, DateTime now) {
    final place = [s.cidade, s.estado ?? s.regiao].nonNulls.join(' · ');
    final details = [
      if (place.isNotEmpty) place else if (s.alcance == 'nacional/internacional') 'nacional',
      languageName(s.idioma),
      if (s.isAggregator) 'agregador',
    ].join(' · ');
    final when = s.atualizadoEm;
    final status = switch (s.ultimoStatus) {
      FetchStatus.ok => when == null ? 'Última atualização OK' : 'Atualizada ${formatRelative(when, now)}',
      FetchStatus.error => 'Erro${when == null ? '' : ' (${formatRelative(when, now)})'}: ${s.ultimoErro ?? 'falha desconhecida'}',
      FetchStatus.unknown => 'Ainda não atualizada',
    };
    return SourceItemVm(
      id: s.id,
      name: s.nome,
      details: details,
      active: s.ativo,
      status: status,
      hasError: s.ultimoStatus == FetchStatus.error,
      note: s.obs,
    );
  }

  void _emit() => _view?.render(model);
}
