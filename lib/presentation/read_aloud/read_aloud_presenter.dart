import 'dart:async';
import 'dart:math' as math;

import '../../core/text_utils.dart';
import '../../domain/ports.dart';
import '../../domain/repositories.dart';
import 'read_aloud_contract.dart';

/// Leitor em voz alta: lê os trechos em ordem (título primeiro), cada um
/// dividido em pedaços que cabem no limite do motor de voz.
///
/// Pausar = parar a fala e guardar a posição (o TTS do Android não pausa);
/// o play seguinte recomeça do pedaço onde parou.
class ReadAloudPresenter {
  ReadAloudPresenter({required this._engine, required this._prefs, this.chunkSize = 600});

  final SpeechEngine _engine;
  final PreferencesRepository _prefs;
  final int chunkSize;

  ReadAloudView? _view;
  List<String> _texts = const [];
  ReadAloudState _state = ReadAloudState.idle;
  int _index = 0;
  int _chunk = 0;
  double _speed = 1.0;
  bool _preparing = false;
  bool _disposed = false;

  /// Cada play/pausa/salto abre uma nova sessão; a fala de uma sessão antiga
  /// que termina depois é ignorada.
  int _session = 0;

  ReadAloudViewModel get model => ReadAloudViewModel(
        state: _state,
        current: _state == ReadAloudState.idle ? null : _index,
        total: _texts.length,
        speed: _speed,
        preparing: _preparing,
      );

  void attach(ReadAloudView view) {
    _view = view;
    _emit();
  }

  void detach() => _view = null;

  /// Carrega a velocidade salva.
  Future<void> start() async {
    final saved = double.tryParse(await _prefs.get(PrefKeys.ttsSpeed) ?? '');
    if (saved != null) _speed = _nearestSpeed(saved);
    _emit();
  }

  /// Textos a ler (título + parágrafos). Se mudarem, a leitura recomeça.
  void load(List<String> texts) {
    if (_sameTexts(texts)) return;
    if (_state != ReadAloudState.idle || _preparing) _cancel();
    _texts = List.unmodifiable(texts);
    _state = ReadAloudState.idle;
    _index = 0;
    _chunk = 0;
    _emit();
  }

  Future<void> togglePlay() => _state == ReadAloudState.playing ? pause() : play();

  Future<void> play() async {
    if (_texts.isEmpty || _state == ReadAloudState.playing || _preparing) return;
    final session = ++_session;
    _preparing = true;
    _emit();
    final ok = await _engine.init();
    _preparing = false;
    if (_disposed || session != _session) return;
    if (!ok) {
      _emit();
      _view?.showMessage(
        'Voz em português (Brasil) indisponível. Instale em Configurações > Acessibilidade > Saída de texto para fala.',
      );
      return;
    }
    await _engine.setRate(_speed);
    if (_disposed || session != _session) return;
    _state = ReadAloudState.playing;
    _emit();
    unawaited(_run(session));
  }

  Future<void> pause() async {
    if (_state != ReadAloudState.playing) return;
    _cancel();
    _state = ReadAloudState.paused;
    _emit();
  }

  Future<void> stop() async {
    _cancel();
    _state = ReadAloudState.idle;
    _index = 0;
    _chunk = 0;
    _emit();
  }

  Future<void> next() => _jump(_index + 1);

  Future<void> previous() => _jump(_index - 1);

  Future<void> setSpeed(double speed) async {
    _speed = _nearestSpeed(speed);
    _emit();
    final playing = _state == ReadAloudState.playing;
    if (playing) _cancel(); // recomeça o pedaço atual já na nova velocidade
    final session = _session;
    await _prefs.set(PrefKeys.ttsSpeed, '$_speed');
    if (!playing || _disposed || session != _session) return;
    await _engine.setRate(_speed);
    if (!_disposed && session == _session) unawaited(_run(session));
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _view = null;
    _cancel();
  }

  Future<void> _jump(int index) async {
    if (_state == ReadAloudState.idle || _texts.isEmpty) return;
    final target = index.clamp(0, _texts.length - 1);
    final playing = _state == ReadAloudState.playing;
    if (playing) _cancel();
    _index = target;
    _chunk = 0;
    _emit();
    if (playing) unawaited(_run(_session));
  }

  Future<void> _run(int session) async {
    while (true) {
      final chunks = chunkText(_texts[_index], math.max(20, math.min(chunkSize, _engine.maxInputLength)));
      while (_chunk < chunks.length) {
        final result = await _engine.speak(chunks[_chunk]);
        if (_disposed || session != _session) return;
        switch (result) {
          case SpeechResult.completed:
            _chunk++;
          case SpeechResult.stopped:
            // Interrompido por fora (ex.: outro app tomou o áudio): pausa.
            _session++;
            _state = ReadAloudState.paused;
            _emit();
            return;
          case SpeechResult.error:
            _session++;
            _state = ReadAloudState.idle;
            _index = 0;
            _chunk = 0;
            _emit();
            _view?.showMessage('A voz do sistema falhou ao ler este trecho.');
            return;
        }
      }
      if (_index >= _texts.length - 1) break;
      _index++;
      _chunk = 0;
      _emit();
    }
    _session++;
    _state = ReadAloudState.idle;
    _index = 0;
    _chunk = 0;
    _emit();
  }

  void _cancel() {
    _session++;
    _preparing = false;
    unawaited(_engine.stop());
  }

  bool _sameTexts(List<String> texts) {
    if (texts.length != _texts.length) return false;
    for (var i = 0; i < texts.length; i++) {
      if (texts[i] != _texts[i]) return false;
    }
    return true;
  }

  static double _nearestSpeed(double v) =>
      speedOptions.reduce((a, b) => (a - v).abs() <= (b - v).abs() ? a : b);

  void _emit() {
    if (!_disposed) _view?.renderReadAloud(model);
  }
}
