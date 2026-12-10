import 'dart:async';
import 'dart:convert';

import '../../core/languages.dart';
import '../../core/text_utils.dart';
import '../models/article.dart';
import '../models/article_content.dart';
import '../ports.dart';
import '../repositories.dart';

enum ModelEventType { downloading, ready, failed }

class ModelEvent {
  const ModelEvent(this.language, this.type);
  final String language;
  final ModelEventType type;
}

abstract final class TranslationFields {
  static const title = 'titulo';
  static const summary = 'resumo';
  static const content = 'conteudo';
}

/// Tradução com cache no banco. Não traduz o que já está em português e
/// prepara (baixa) o modelo de cada idioma só quando ele é necessário.
class TranslationService {
  TranslationService(
    this._translator,
    this._store, {
    this._clock = const SystemClock(),
    this.retryAfterFailure = const Duration(minutes: 2),
  });

  final Translator _translator;
  final TranslationStore _store;
  final Clock _clock;
  final Duration retryAfterFailure;

  final _events = StreamController<ModelEvent>.broadcast();
  final _preparing = <String, Future<bool>>{};
  final _failedAt = <String, DateTime>{};

  /// Início/fim do download de modelos, para a interface avisar o usuário.
  Stream<ModelEvent> get modelEvents => _events.stream;

  bool needsTranslation(String language) => !isPortuguese(language);

  bool canTranslate(String language) =>
      needsTranslation(language) && _translator.supports(primaryLanguage(language));

  /// Garante o modelo do idioma. Retorna false se não for possível agora
  /// (sem rede, por exemplo); nesse caso só tenta de novo após um intervalo.
  Future<bool> ensureReady(String language) {
    final lang = primaryLanguage(language);
    final failed = _failedAt[lang];
    if (failed != null && _clock.now().difference(failed) < retryAfterFailure) {
      return Future.value(false);
    }
    return _preparing[lang] ??= _prepare(lang);
  }

  Future<bool> _prepare(String lang) async {
    try {
      if (await _translator.isReady(lang)) return true;
      _events.add(ModelEvent(lang, ModelEventType.downloading));
      await _translator.prepare(lang);
      _failedAt.remove(lang);
      _events.add(ModelEvent(lang, ModelEventType.ready));
      return true;
    } catch (_) {
      _failedAt[lang] = _clock.now();
      _preparing.remove(lang)?.ignore();
      _events.add(ModelEvent(lang, ModelEventType.failed));
      return false;
    }
  }

  /// Traduz títulos pendentes na ordem da lista. Idiomas com modelo pronto vão
  /// primeiro; depois cada idioma novo baixa o modelo e traduz os seus.
  Future<void> translateTitles(
    List<Article> articles, {
    required bool Function() isCancelled,
    required void Function(int articleId, String text) onTranslated,
  }) async {
    final pending = articles.where((a) => a.tituloTraduzido == null && canTranslate(a.idioma)).toList();
    if (pending.isEmpty) return;
    final languages = <String>[];
    for (final a in pending) {
      final l = primaryLanguage(a.idioma);
      if (!languages.contains(l)) languages.add(l);
    }
    final ready = <String>{};
    for (final l in languages) {
      if (await _translator.isReady(l)) ready.add(l);
    }
    final order = [...languages.where(ready.contains), ...languages.where((l) => !ready.contains(l))];
    for (final lang in order) {
      if (isCancelled()) return;
      if (!await ensureReady(lang)) continue;
      for (final a in pending.where((a) => primaryLanguage(a.idioma) == lang)) {
        if (isCancelled()) return;
        try {
          final text = await _translate(a.titulo, lang);
          await _store.put(a.id, TranslationFields.title, text);
          onTranslated(a.id, text);
        } catch (_) {
          // Mantém o título original; tenta de novo numa próxima carga.
        }
      }
    }
  }

  /// Traduz um campo curto com cache. Retorna null se não houver tradução.
  Future<String?> translateField(int articleId, String field, String text, String language) async {
    if (!canTranslate(language) || text.trim().isEmpty) return null;
    final cached = await _store.get(articleId, field);
    if (cached != null) return cached;
    if (!await ensureReady(language)) return null;
    final result = await _translate(text, primaryLanguage(language));
    await _store.put(articleId, field, result);
    return result;
  }

  Future<List<String?>?> cachedBlocks(int articleId) async {
    final json = await _store.get(articleId, TranslationFields.content);
    if (json == null) return null;
    return (jsonDecode(json) as List<dynamic>).cast<String?>();
  }

  /// Traduz os textos dos blocos (parágrafos, títulos, legendas), em ordem.
  /// [onProgress] recebe a lista parcial para exibição progressiva.
  Future<List<String?>?> translateBlocks(
    int articleId,
    List<ContentBlock> blocks,
    String language, {
    void Function(List<String?> partial, int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (!canTranslate(language)) return null;
    final cached = await cachedBlocks(articleId);
    if (cached != null && cached.length == blocks.length) return cached;
    if (!await ensureReady(language)) return null;
    final lang = primaryLanguage(language);
    final result = List<String?>.filled(blocks.length, null);
    final total = blocks.where((b) => b.hasText).length;
    var done = 0;
    for (var i = 0; i < blocks.length; i++) {
      if (isCancelled?.call() ?? false) return null;
      final b = blocks[i];
      if (!b.hasText) continue;
      result[i] = await _translate(b.text!, lang);
      done++;
      onProgress?.call(List.unmodifiable(result), done, total);
    }
    await _store.put(articleId, TranslationFields.content, jsonEncode(result));
    return result;
  }

  /// Textos longos vão em pedaços (melhor qualidade e sem estourar limites).
  Future<String> _translate(String text, String lang) async {
    if (text.length <= 1500) return _translator.translate(text, from: lang);
    final parts = <String>[];
    for (final chunk in chunkText(text, 1000)) {
      parts.add(await _translator.translate(chunk, from: lang));
    }
    return parts.join(' ');
  }

  void dispose() => _events.close();
}
