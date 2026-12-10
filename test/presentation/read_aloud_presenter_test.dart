import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/domain/ports.dart';
import 'package:mundonews/domain/repositories.dart';
import 'package:mundonews/presentation/read_aloud/read_aloud_contract.dart';
import 'package:mundonews/presentation/read_aloud/read_aloud_presenter.dart';

import '../fakes.dart';

/// Motor de voz controlado pelo teste: cada fala fica pendente até
/// [finish] ou [stop].
class FakeSpeechEngine implements SpeechEngine {
  bool available = true;
  int initCalls = 0;
  int stops = 0;
  final spoken = <String>[];
  final rates = <double>[];
  Completer<SpeechResult>? _pending;

  bool get speaking => _pending != null;

  @override
  int maxInputLength = 4000;

  @override
  Future<bool> init() async {
    initCalls++;
    return available;
  }

  @override
  Future<SpeechResult> speak(String text) {
    _complete(SpeechResult.stopped);
    spoken.add(text);
    return (_pending = Completer()).future;
  }

  @override
  Future<void> stop() async {
    stops++;
    _complete(SpeechResult.stopped);
  }

  @override
  Future<void> setRate(double rate) async => rates.add(rate);

  @override
  Future<void> dispose() async {}

  /// Termina a fala atual com [result] e deixa o presenter reagir.
  Future<void> finish([SpeechResult result = SpeechResult.completed]) async {
    _complete(result);
    await pumpEventQueue();
  }

  void _complete(SpeechResult r) {
    final p = _pending;
    _pending = null;
    if (p != null && !p.isCompleted) p.complete(r);
  }
}

class RecordingReadAloudView implements ReadAloudView {
  final renders = <ReadAloudViewModel>[];
  final messages = <String>[];
  ReadAloudViewModel get last => renders.last;
  @override
  void renderReadAloud(ReadAloudViewModel model) => renders.add(model);
  @override
  void showMessage(String message) => messages.add(message);
}

void main() {
  late FakeSpeechEngine engine;
  late FakePrefs prefs;
  late RecordingReadAloudView view;

  ReadAloudPresenter build({int chunkSize = 600}) {
    final p = ReadAloudPresenter(engine: engine, prefs: prefs, chunkSize: chunkSize);
    p.attach(view);
    return p;
  }

  setUp(() {
    engine = FakeSpeechEngine();
    prefs = FakePrefs();
    view = RecordingReadAloudView();
  });

  test('lê título e parágrafos em ordem, marcando o trecho atual', () async {
    final p = build()..load(['Título', 'Primeiro.', 'Segundo.']);
    expect(view.last.available, isTrue);
    expect(view.last.current, isNull);

    await p.play();
    await pumpEventQueue();
    expect(engine.spoken, ['Título']);
    expect(view.last.state, ReadAloudState.playing);
    expect(view.last.current, 0);

    await engine.finish();
    expect(engine.spoken.last, 'Primeiro.');
    expect(view.last.current, 1);
    expect(view.last.positionLabel, '2/3');

    await engine.finish();
    await engine.finish();
    expect(engine.spoken, ['Título', 'Primeiro.', 'Segundo.']);
    expect(view.last.state, ReadAloudState.idle);
    expect(view.last.current, isNull);
  });

  test('parágrafo longo vira pedaços dentro do limite, sem avançar o destaque', () async {
    final long = List.generate(6, (i) => 'Frase número $i do parágrafo longo.').join(' ');
    final p = build(chunkSize: 80)..load(['T', long]);
    await p.play();
    await engine.finish(); // título
    final before = engine.spoken.length;
    while (view.last.state == ReadAloudState.playing) {
      expect(view.last.current, 1);
      await engine.finish();
    }
    final chunks = engine.spoken.sublist(before - 1);
    expect(chunks.length, greaterThan(1));
    expect(chunks.every((c) => c.length <= 80), isTrue);
    expect(chunks.join(' '), long);
  });

  test('o limite do motor vence o tamanho de pedaço configurado', () async {
    engine.maxInputLength = 40;
    final p = build()..load(['Uma frase razoavelmente comprida aqui. Outra frase comprida também.']);
    await p.play();
    await pumpEventQueue();
    expect(engine.spoken.single.length, lessThanOrEqualTo(40));
  });

  test('pausa guarda a posição e o play continua do mesmo pedaço', () async {
    final p = build()..load(['Título', 'Primeiro.', 'Segundo.']);
    await p.play();
    await engine.finish();
    expect(engine.spoken.last, 'Primeiro.');

    await p.togglePlay();
    await pumpEventQueue();
    expect(view.last.state, ReadAloudState.paused);
    expect(view.last.current, 1);
    expect(engine.speaking, isFalse);
    final count = engine.spoken.length;

    await p.togglePlay();
    await pumpEventQueue();
    expect(engine.spoken.length, count + 1);
    expect(engine.spoken.last, 'Primeiro.');
    expect(view.last.state, ReadAloudState.playing);
  });

  test('parar volta ao início', () async {
    final p = build()..load(['Título', 'Primeiro.']);
    await p.play();
    await engine.finish();
    await p.stop();
    await pumpEventQueue();
    expect(view.last.state, ReadAloudState.idle);
    expect(view.last.current, isNull);
    expect(engine.speaking, isFalse);
    await p.play();
    await pumpEventQueue();
    expect(engine.spoken.last, 'Título');
  });

  test('próximo/anterior saltam de parágrafo; tocando, já fala o novo', () async {
    final p = build()..load(['T', 'A.', 'B.', 'C.']);
    await p.play();
    await pumpEventQueue();
    await p.next();
    await pumpEventQueue();
    expect(view.last.current, 1);
    expect(engine.spoken.last, 'A.');
    await p.next();
    await p.next();
    await p.next(); // não passa do último
    await pumpEventQueue();
    expect(view.last.current, 3);
    expect(engine.spoken.last, 'C.');
    expect(view.last.canGoForward, isFalse);

    await p.pause();
    await p.previous();
    await pumpEventQueue();
    expect(view.last.current, 2);
    expect(view.last.state, ReadAloudState.paused);
    expect(engine.spoken.last, 'C.', reason: 'pausado: só move a posição');
  });

  test('velocidade é salva, aplicada e recomeça o pedaço atual', () async {
    final p = build()..load(['Título', 'Primeiro.']);
    await p.play();
    await pumpEventQueue();
    expect(engine.rates, [1.0]);

    await p.setSpeed(1.4); // arredonda para a opção mais próxima
    await pumpEventQueue();
    expect(view.last.speed, 1.5);
    expect(view.last.speedText, '1,5×');
    expect(speedLabel(0.75), '0,75×');
    expect(prefs.values[PrefKeys.ttsSpeed], '1.5');
    expect(engine.rates.last, 1.5);
    expect(engine.spoken, ['Título', 'Título']);
    expect(view.last.state, ReadAloudState.playing);

    final again = build();
    await again.start();
    expect(again.model.speed, 1.5);
  });

  test('sem voz pt-BR: avisa e não toca', () async {
    engine.available = false;
    final p = build()..load(['Título']);
    await p.play();
    await pumpEventQueue();
    expect(engine.spoken, isEmpty);
    expect(view.last.state, ReadAloudState.idle);
    expect(view.last.preparing, isFalse);
    expect(view.messages.single, contains('indisponível'));
  });

  test('textos novos (ex.: tradução terminou) param e recomeçam; iguais são ignorados', () async {
    final p = build()..load(['Title', 'First.']);
    await p.play();
    await engine.finish();
    p.load(['Title', 'First.']);
    expect(view.last.state, ReadAloudState.playing);

    p.load(['Título', 'Primeiro.']);
    await pumpEventQueue();
    expect(view.last.state, ReadAloudState.idle);
    expect(view.last.total, 2);
    expect(engine.speaking, isFalse);
  });

  test('interrupção externa pausa; erro do motor para e avisa', () async {
    final p = build()..load(['Título', 'Primeiro.']);
    await p.play();
    await engine.finish(SpeechResult.stopped);
    expect(view.last.state, ReadAloudState.paused);
    expect(view.last.current, 0);

    await p.play();
    await engine.finish(SpeechResult.error);
    expect(view.last.state, ReadAloudState.idle);
    expect(view.messages.single, contains('falhou'));
  });

  test('dispose para a fala e ignora o que chegar depois', () async {
    final p = build()..load(['Título', 'Primeiro.']);
    await p.play();
    await pumpEventQueue();
    final renders = view.renders.length;
    p.dispose();
    await pumpEventQueue();
    expect(engine.stops, greaterThan(0));
    expect(engine.speaking, isFalse);
    expect(engine.spoken, ['Título']);
    expect(view.renders.length, renders);
  });
}
