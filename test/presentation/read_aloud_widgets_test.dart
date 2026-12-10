import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mundonews/presentation/article/article_page.dart';
import 'package:mundonews/presentation/read_aloud/read_aloud_bar.dart';
import 'package:mundonews/presentation/read_aloud/read_aloud_contract.dart';

void main() {
  Future<List<String>> pumpBar(WidgetTester tester, ReadAloudViewModel model, {Brightness b = Brightness.light}) async {
    final calls = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: b, colorSchemeSeed: const Color(0xFF0B6E99)),
      home: Scaffold(
        body: const Padding(
          padding: EdgeInsets.all(20),
          child: Column(children: [
            SpeechHighlight(active: true, child: Text('Trecho em leitura')),
            SpeechHighlight(active: false, child: Text('Outro trecho')),
          ]),
        ),
        bottomNavigationBar: ReadAloudBar(
          model: model,
          onTogglePlay: () => calls.add('play'),
          onStop: () => calls.add('stop'),
          onPrevious: () => calls.add('prev'),
          onNext: () => calls.add('next'),
          onSpeed: (s) => calls.add('speed $s'),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    return calls;
  }

  testWidgets('barra parada: só o play e a velocidade respondem', (tester) async {
    final calls = await pumpBar(tester, const ReadAloudViewModel(total: 3));
    expect(find.text('Ouvir a matéria'), findsOneWidget);
    expect(find.text('1,0×'), findsOneWidget);
    await tester.tap(find.byTooltip('Ouvir'));
    await tester.tap(find.byTooltip('Próximo trecho'));
    await tester.tap(find.byTooltip('Parar'));
    expect(calls, ['play']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tocando: pausa, salta, para e troca a velocidade', (tester) async {
    final calls = await pumpBar(
      tester,
      const ReadAloudViewModel(state: ReadAloudState.playing, current: 1, total: 3, speed: 1.25),
      b: Brightness.dark,
    );
    expect(find.text('Lendo 2/3'), findsOneWidget);
    await tester.tap(find.byTooltip('Pausar'));
    await tester.tap(find.byTooltip('Trecho anterior'));
    await tester.tap(find.byTooltip('Próximo trecho'));
    await tester.tap(find.byTooltip('Parar'));
    await tester.tap(find.text('1,25×'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1,5×').last);
    await tester.pumpAndSettle();
    expect(calls, ['play', 'prev', 'next', 'stop', 'speed 1.5']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preparando a voz mostra progresso e bloqueia o play', (tester) async {
    final calls = await pumpBar(tester, const ReadAloudViewModel(total: 2, preparing: true));
    expect(find.text('Preparando a voz…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byTooltip('Ouvir'));
    expect(calls, isEmpty);
  });
}
