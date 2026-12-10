import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/domain/models/geo_filter.dart';
import 'package:mundonews/presentation/filter/filter_contract.dart';
import 'package:mundonews/presentation/filter/filter_presenter.dart';

import '../fakes.dart';

class RecordingFilterView implements FilterView {
  final renders = <FilterViewModel>[];
  FilterViewModel get last => renders.last;
  @override
  void renderFilter(FilterViewModel model) => renders.add(model);
}

void main() {
  late FakeSourceRepository repo;
  late RecordingFilterView view;

  const sa = 'América do Sul';
  setUp(() {
    repo = FakeSourceRepository([
      geoSource(1, continente: sa, pais: 'Brasil'),
      geoSource(2, continente: sa, pais: 'Brasil', regiao: 'Nordeste', estado: 'PE', cidade: 'Recife'),
      geoSource(3, continente: sa, pais: 'Brasil', regiao: 'Nordeste', estado: 'BA', cidade: 'Salvador'),
      geoSource(4, continente: sa, pais: 'Brasil', regiao: 'Sudeste', estado: 'SP', cidade: 'São Paulo'),
      geoSource(5, continente: sa, pais: 'Argentina'),
      geoSource(6, continente: sa, pais: 'Argentina', cidade: 'Córdoba'), // sem região nem estado
      geoSource(7, continente: 'Europa', pais: 'Portugal', cidade: 'Lisboa'),
      geoSource(8, continente: 'Europa', pais: 'Portugal', cidade: 'Porto', ativo: false),
    ]);
    view = RecordingFilterView();
  });

  Future<FilterPresenter> build([GeoFilter initial = GeoFilter.world]) async {
    final p = FilterPresenter(sources: repo, initial: initial);
    p.attach(view);
    await p.start();
    return p;
  }

  List<GeoLevel> levels() => [for (final l in view.last.levels) l.level];
  List<String> options(GeoLevel level) =>
      [for (final o in view.last.levels.firstWhere((l) => l.level == level).options) o.value];

  test('"Mundo": só o nível de continente, com as fontes nacionais', () async {
    await build();
    expect(levels(), [GeoLevel.continente]);
    expect(options(GeoLevel.continente), ['América do Sul', 'Europa']);
    expect(view.last.isWorld, isTrue);
    expect(view.last.label, 'Mundo');
    expect(view.last.sourceCount, 2); // Brasil e Argentina nacionais
    expect(view.last.loading, isFalse);
  });

  test('cascata: continente > país > região > estado > cidade', () async {
    final p = await build();
    await p.select(GeoLevel.continente, sa);
    expect(levels(), [GeoLevel.continente, GeoLevel.pais]);
    expect(view.last.levels[1].options.map((o) => o.label), ['🇦🇷 Argentina', '🇧🇷 Brasil']);

    await p.select(GeoLevel.pais, 'Brasil');
    expect(levels(), [GeoLevel.continente, GeoLevel.pais, GeoLevel.regiao]);
    expect(options(GeoLevel.regiao), ['Nordeste', 'Sudeste']);
    expect(view.last.sourceCount, 4);

    await p.select(GeoLevel.regiao, 'Nordeste');
    await p.select(GeoLevel.estado, 'PE');
    expect(options(GeoLevel.cidade), ['Recife']);
    await p.select(GeoLevel.cidade, 'Recife');
    expect(view.last.label, 'América do Sul › Brasil › Nordeste › PE › Recife');
    expect(view.last.sourceCount, 1);
    expect(p.draft.valueOf(GeoLevel.cidade), 'Recife');
  });

  test('pula níveis vazios (país sem região nem estado vai direto à cidade)', () async {
    final p = await build();
    await p.select(GeoLevel.continente, sa);
    await p.select(GeoLevel.pais, 'Argentina');
    expect(levels(), [GeoLevel.continente, GeoLevel.pais, GeoLevel.cidade]);
    expect(options(GeoLevel.cidade), ['Córdoba']);
  });

  test('ordem alfabética ignora acentos', () async {
    repo.sources.add(geoSource(9, continente: 'África', pais: 'Quênia'));
    repo.sources.add(geoSource(10, continente: 'Ásia', pais: 'Japão'));
    await build();
    expect(options(GeoLevel.continente), ['África', 'América do Sul', 'Ásia', 'Europa']);
  });

  test('fontes desativadas não viram opção', () async {
    final p = await build();
    await p.select(GeoLevel.continente, 'Europa');
    await p.select(GeoLevel.pais, 'Portugal');
    expect(options(GeoLevel.cidade), ['Lisboa']);
  });

  test('tocar de novo desmarca e recolhe os níveis abaixo; limpar volta a "Mundo"', () async {
    final p = await build();
    await p.select(GeoLevel.continente, sa);
    await p.select(GeoLevel.pais, 'Brasil');
    await p.select(GeoLevel.pais, 'Brasil');
    expect(levels(), [GeoLevel.continente, GeoLevel.pais]);
    expect(view.last.levels.last.selected, isNull);

    await p.clear();
    expect(p.draft, GeoFilter.world);
    expect(levels(), [GeoLevel.continente]);
  });

  test('abre já expandido na seleção salva, mesmo se a opção sumiu', () async {
    const saved = GeoFilter({GeoLevel.continente: 'Europa', GeoLevel.pais: 'Portugal', GeoLevel.cidade: 'Porto'});
    await build(saved);
    expect(levels(), [GeoLevel.continente, GeoLevel.pais, GeoLevel.cidade]);
    expect(view.last.levels.last.selected, 'Porto');
    expect(options(GeoLevel.cidade), ['Lisboa', 'Porto']);
    expect(view.last.sourceCount, 0);
    expect(view.last.sourceCountLabel, 'Nenhuma fonte ativa aqui');
  });
}
