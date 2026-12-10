import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';

import '../domain/ports.dart';

/// [SpeechEngine] com o TTS do próprio Android (flutter_tts), voz pt-BR.
///
/// O `speak` do plugin não completa quando a fala é interrompida, então o
/// fim de cada fala vem dos eventos (início, fim, cancelamento, erro) e
/// completa um [Completer] nosso.
class FlutterTtsEngine implements SpeechEngine {
  FlutterTtsEngine({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  static const language = 'pt-BR';

  final FlutterTts _tts;
  Future<bool>? _init;
  Completer<SpeechResult>? _current;

  /// O `stop()` gera um "cancelado" atrasado da fala anterior. Eventos de
  /// fim/cancelamento só valem depois que a fala atual começou.
  bool _started = false;
  int _maxInput = 3900;

  @override
  int get maxInputLength => _maxInput;

  @override
  Future<bool> init() => _init ??= _doInit().then((ok) {
        if (!ok) _init = null; // permite tentar de novo depois de instalar a voz
        return ok;
      });

  Future<bool> _doInit() async {
    _tts
      ..setStartHandler(() => _started = true)
      ..setCompletionHandler(() {
        if (_started) _finish(SpeechResult.completed);
      })
      ..setCancelHandler(() {
        if (_started) _finish(SpeechResult.stopped);
      })
      ..setErrorHandler((_) => _finish(SpeechResult.error));
    try {
      await _tts.awaitSpeakCompletion(false);
      final available = await _tts.isLanguageAvailable(language);
      if (available != true) return false;
      final set = await _tts.setLanguage(language);
      if (set != 1 && set != true) return false;
      final max = await _tts.getMaxSpeechInputLength;
      if (max != null && max > 200) _maxInput = max - 100;
      return true;
    } on Exception {
      return false;
    }
  }

  @override
  Future<SpeechResult> speak(String text) async {
    _finish(SpeechResult.stopped);
    final completer = Completer<SpeechResult>();
    _current = completer;
    _started = false;
    try {
      final r = await _tts.speak(text, focus: true);
      if (r != 1 && r != true) _finish(SpeechResult.error, only: completer);
    } on Exception {
      _finish(SpeechResult.error, only: completer);
    }
    return completer.future;
  }

  @override
  Future<void> stop() async {
    _finish(SpeechResult.stopped);
    try {
      await _tts.stop();
    } on Exception {
      // Já parado.
    }
  }

  /// 1.0 = normal. No Android o plugin multiplica por 2 (0.5 é o normal).
  @override
  Future<void> setRate(double rate) async {
    await _tts.setSpeechRate((rate / 2).clamp(0.1, 1.0));
  }

  @override
  Future<void> dispose() => stop();

  void _finish(SpeechResult result, {Completer<SpeechResult>? only}) {
    final c = _current;
    if (c == null || (only != null && !identical(c, only))) return;
    _current = null;
    _started = false;
    if (!c.isCompleted) c.complete(result);
  }
}
