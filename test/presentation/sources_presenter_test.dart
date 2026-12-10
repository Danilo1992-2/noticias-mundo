import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/domain/models/source.dart';
import 'package:mundonews/presentation/sources/sources_contract.dart';
import 'package:mundonews/presentation/sources/sources_presenter.dart';

import '../fakes.dart';

class RecordingSourcesView implements SourcesView {
  SourcesViewModel? last;
  @override
  void render(SourcesViewModel model) => last = model;
}

void main() {
  late FakeSourceRepository repo;
  late RecordingSourcesView view;
  late SourcesPresenter p;

  setUp(() async {
    repo = FakeSourceRepository([
      geoSource(1, nome: 'Clarín', pais: 'Argentina'),
      geoSource(2, nome: 'JC Recife', pais: 'Brasil', regiao: 'Nordeste', estado: 'PE', cidade: 'Recife',
          status: FetchStatus.error, erro: 'HTTP 404'),
      geoSource(3, nome: 'g1', pais: 'Brasil', status: FetchStatus.ok),
      geoSource(4, nome: 'Folha BV', pais: 'Brasil', estado: 'RR', cidade: 'Boa Vista', ativo: false,
          obs: 'Substituído por outro veículo'),
    ]);
    view = RecordingSourcesView();
    p = SourcesPresenter(sources: repo, clock: FakeClock(DateTime(2026, 12, 10, 13)));
    p.attach(view);
    await p.start();
  });

  test('agrupa por país (Brasil primeiro), nacionais antes das locais', () {
    final m = view.last!;
    expect(m.loading, isFalse);
    expect(m.sections.map((s) => s.title), ['🇧🇷 Brasil', '🇦🇷 Argentina']);
    expect(m.sections.first.items.map((i) => i.name), ['g1', 'Folha BV', 'JC Recife']);
    expect(m.summary, '3 de 4 ativas · 1 com erro');
  });

  test('mostra status da última atualização e a observação', () {
    final items = {for (final s in view.last!.sections) ...{for (final i in s.items) i.name: i}};
    expect(items['g1']!.status, 'Atualizada há 2 h');
    expect(items['JC Recife']!.status, contains('HTTP 404'));
    expect(items['JC Recife']!.hasError, isTrue);
    expect(items['JC Recife']!.details, 'Recife · PE · português');
    expect(items['Clarín']!.status, 'Ainda não atualizada');
    expect(items['Folha BV']!.note, contains('Substituído'));
    expect(items['Folha BV']!.active, isFalse);
  });

  test('busca ignora acentos; filtro de erros', () {
    p.setQuery('clarin');
    expect(view.last!.sections.single.items.single.name, 'Clarín');
    p.setQuery('recife');
    expect(view.last!.sections.single.items.single.name, 'JC Recife');
    p.setQuery('');
    p.setOnlyErrors(true);
    expect(view.last!.sections.single.items.single.name, 'JC Recife');
  });

  test('ativar/desativar grava e marca que algo mudou', () async {
    expect(p.changed, isFalse);
    await p.toggle(4);
    expect(repo.sources.firstWhere((s) => s.id == 4).ativo, isTrue);
    expect(view.last!.summary, startsWith('4 de 4 ativas'));
    expect(p.changed, isTrue);
  });
}
