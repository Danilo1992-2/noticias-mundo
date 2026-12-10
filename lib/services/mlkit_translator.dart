import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import '../domain/ports.dart';

/// Tradução no aparelho com Google ML Kit. Os modelos (~30 MB por idioma)
/// são baixados na primeira vez que o idioma aparece.
class MlKitTranslator implements Translator {
  static const _target = TranslateLanguage.portuguese;

  final _models = OnDeviceTranslatorModelManager();
  final _translators = <String, OnDeviceTranslator>{};

  @override
  bool supports(String language) => BCP47Code.fromRawValue(language) != null;

  @override
  Future<bool> isReady(String language) async {
    final lang = BCP47Code.fromRawValue(language);
    if (lang == null) return false;
    return await _models.isModelDownloaded(lang.bcpCode) && await _models.isModelDownloaded(_target.bcpCode);
  }

  @override
  Future<void> prepare(String language) async {
    final lang = BCP47Code.fromRawValue(language);
    if (lang == null) throw UnsupportedError('Idioma sem tradução: $language');
    for (final code in {_target.bcpCode, lang.bcpCode}) {
      if (await _models.isModelDownloaded(code)) continue;
      final ok = await _models.downloadModel(code, isWifiRequired: false);
      if (!ok) throw StateError('Falha ao baixar o modelo "$code"');
    }
  }

  @override
  Future<String> translate(String text, {required String from}) async {
    if (text.trim().isEmpty) return text;
    final translator = _translators.putIfAbsent(
      from,
      () => OnDeviceTranslator(sourceLanguage: BCP47Code.fromRawValue(from)!, targetLanguage: _target),
    );
    return translator.translateText(text);
  }

  Future<void> dispose() async {
    for (final t in _translators.values) {
      await t.close();
    }
    _translators.clear();
  }
}
