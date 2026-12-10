import 'dart:async';

import '../../core/languages.dart';
import '../../core/relative_time.dart';
import '../../domain/models/article.dart';
import '../../domain/models/article_content.dart';
import '../../domain/ports.dart';
import '../../domain/repositories.dart';
import '../../domain/services/article_loader.dart';
import '../../domain/services/translation_service.dart';
import '../common/countries.dart';
import 'article_contract.dart';

/// Lógica do modo leitura. Dart puro: não importa Flutter.
class ArticlePresenter {
  ArticlePresenter({
    required this._articles,
    required this._loader,
    required this._translation,
    required this._links,
    this._clock = const SystemClock(),
    this.onSpeechTextsChanged,
  });

  final ArticleRepository _articles;
  final ArticleLoader _loader;
  final TranslationService _translation;
  final LinkOpener _links;
  final Clock _clock;

  /// Avisado quando os textos em pt-BR para leitura em voz mudam.
  final void Function(List<String> texts)? onSpeechTextsChanged;

  ArticleView? _view;
  Article? _article;
  ArticleContent? _content;
  ArticleStatus _status = ArticleStatus.loading;
  String? _progress;
  String? _failure;
  String? _titlePt;
  String? _summaryPt;
  List<String?>? _blocksPt;
  bool _showOriginal = false;
  bool _translating = false;
  bool _translationFailed = false;
  int _translatedCount = 0;
  int _translateTotal = 0;
  bool _disposed = false;
  DateTime _lastEmit = DateTime.fromMillisecondsSinceEpoch(0);
  List<String> _lastSpeech = const [];

  void attach(ArticleView view) {
    _view = view;
    _emit();
  }

  void detach() {
    _view = null;
    _disposed = true;
  }

  Future<void> start(int articleId) async {
    final article = await _articles.byId(articleId);
    if (article == null) {
      _status = ArticleStatus.failed;
      _failure = 'Matéria não encontrada (pode ter sido apagada após 7 dias).';
      _emit();
      return;
    }
    _article = article;
    _titlePt = article.tituloTraduzido;
    _emit();
    await _load(force: false);
  }

  Future<void> retry() => _load(force: true);

  void toggleOriginal() {
    _showOriginal = !_showOriginal;
    _emit();
  }

  Future<void> openInBrowser() async {
    final url = _content?.finalUrl ?? _article?.url;
    if (url == null) return;
    if (!await _links.open(url)) _view?.showMessage('Não foi possível abrir o navegador.');
  }

  Future<void> toggleFavorite() async {
    final a = _article;
    if (a == null) return;
    await _articles.setFavorite(a.id, !a.favorito);
    _article = a.copyWith(favorito: !a.favorito);
    _emit();
    _view?.showMessage(a.favorito ? 'Removida dos favoritos.' : 'Salva nos favoritos (fica disponível offline).');
  }

  Future<void> _load({required bool force}) async {
    final a = _article!;
    _status = ArticleStatus.loading;
    _progress = 'Carregando…';
    _failure = null;
    _emit();

    final titleJob = _translateTitle(a);
    final content = await _loader.load(a, force: force, onStage: (stage) {
      _progress = switch (stage) {
        LoadStage.resolving => 'Abrindo o link do Google News…',
        LoadStage.downloading => 'Baixando a matéria…',
        LoadStage.extracting => 'Preparando o modo leitura…',
      };
      _emit();
    });
    if (_disposed) return;
    _content = content;
    _progress = null;
    switch (content.status) {
      case ContentStatus.ok:
        _status = ArticleStatus.ready;
        _emit();
        await titleJob;
        await _translateBlocks(a, content);
      case ContentStatus.paywall:
      case ContentStatus.failed:
        _status = content.status == ContentStatus.paywall ? ArticleStatus.paywall : ArticleStatus.failed;
        _failure = content.reason;
        _emit();
        await titleJob;
        await _translateSummary(a);
    }
  }

  Future<void> _translateTitle(Article a) async {
    if (_titlePt != null || !_translation.canTranslate(a.idioma)) return;
    try {
      _titlePt = await _translation.translateField(a.id, TranslationFields.title, a.titulo, a.idioma);
    } catch (_) {
      // Mantém o original.
    }
    if (!_disposed) _emit();
  }

  Future<void> _translateSummary(Article a) async {
    final summary = a.resumo;
    if (summary == null || !_translation.canTranslate(a.idioma)) {
      _emit();
      return;
    }
    _translating = true;
    _emit();
    try {
      _summaryPt = await _translation.translateField(a.id, TranslationFields.summary, summary, a.idioma);
      _translationFailed = _summaryPt == null;
    } catch (_) {
      _translationFailed = true;
    }
    _translating = false;
    if (!_disposed) _emit();
  }

  Future<void> _translateBlocks(Article a, ArticleContent content) async {
    if (!_translation.canTranslate(a.idioma)) {
      _emit();
      return;
    }
    _translating = true;
    _translateTotal = content.blocks.where((b) => b.hasText).length;
    _blocksPt = await _translation.cachedBlocks(a.id);
    _emit();
    List<String?>? result;
    try {
      result = await _translation.translateBlocks(
        a.id,
        content.blocks,
        a.idioma,
        isCancelled: () => _disposed,
        onProgress: (partial, done, total) {
          _blocksPt = partial;
          _translatedCount = done;
          final now = _clock.now();
          if (now.difference(_lastEmit) > const Duration(milliseconds: 250)) _emit();
        },
      );
    } catch (_) {
      result = null;
    }
    if (_disposed) return;
    _translating = false;
    _translationFailed = result == null;
    if (result != null) _blocksPt = result;
    _emit();
  }

  ArticleViewModel _build() {
    final a = _article;
    if (a == null) {
      return ArticleViewModel(status: _status, failureReason: _failure, progressLabel: _progress);
    }
    final needs = _translation.canTranslate(a.idioma);
    final original = _showOriginal && needs;
    final content = _content;
    final blocks = <ArticleBlockVm>[];
    final speech = <String>[];
    final titlePt = _titlePt;
    final title = original ? a.titulo : (titlePt ?? a.titulo);
    var speechReady = !needs || titlePt != null;
    speech.add(titlePt ?? a.titulo);

    if (content != null && _status == ArticleStatus.ready) {
      for (var i = 0; i < content.blocks.length; i++) {
        final b = content.blocks[i];
        final translated = (_blocksPt != null && i < _blocksPt!.length) ? _blocksPt![i] : null;
        final pending = needs && !original && b.hasText && translated == null;
        final text = original ? b.text : (translated ?? b.text);
        int? speechIndex;
        if (b.isText && b.hasText) {
          speechIndex = speech.length;
          speech.add(translated ?? b.text!);
          if (needs && translated == null) speechReady = false;
        }
        blocks.add(ArticleBlockVm(type: b.type, text: text, src: b.src, pending: pending, speechIndex: speechIndex));
      }
    }

    String? summary;
    if (_status == ArticleStatus.paywall || _status == ArticleStatus.failed) {
      summary = original ? a.resumo : (_summaryPt ?? a.resumo);
      final spoken = _summaryPt ?? (needs ? null : a.resumo);
      if (spoken != null) speech.add(spoken);
      if (needs && a.resumo != null && _summaryPt == null) speechReady = false;
    }
    if (_status == ArticleStatus.loading) speechReady = false;

    final finalSpeech = speechReady ? List<String>.unmodifiable(speech) : const <String>[];
    if (!_sameList(finalSpeech, _lastSpeech)) {
      _lastSpeech = finalSpeech;
      onSpeechTextsChanged?.call(finalSpeech);
    }

    final flag = flagOf(a.pais);
    final placeName = a.cidade ?? a.pais ?? '';
    return ArticleViewModel(
      status: _status,
      progressLabel: _progress,
      title: title,
      source: a.sourceIsAggregator ? (a.veiculoOrigem ?? a.sourceName) : a.sourceName,
      via: a.sourceIsAggregator ? 'via Google News' : null,
      place: [if (flag.isNotEmpty) flag, if (placeName.isNotEmpty) placeName].join(' '),
      date: formatRelative(a.publicadoEm, _clock.now()),
      leadImage: content?.leadImage ?? a.imagemUrl,
      blocks: blocks,
      summary: summary,
      failureReason: _failure,
      favorite: a.favorito,
      canShowOriginal: needs,
      showingOriginal: original,
      translating: _translating,
      translationLabel: _translationLabel(a, needs, original),
      speechTexts: finalSpeech,
    );
  }

  String? _translationLabel(Article a, bool needs, bool original) {
    if (!needs) return null;
    final lang = languageName(a.idioma);
    if (original) return 'Texto original em $lang';
    if (_translating) {
      return _translateTotal > 0 ? 'Traduzindo do $lang… $_translatedCount/$_translateTotal' : 'Traduzindo do $lang…';
    }
    if (_translationFailed) return 'Tradução indisponível agora (modelo do $lang não baixado). Mostrando o original.';
    return 'Traduzido automaticamente do $lang';
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _emit() {
    if (_disposed) return;
    _lastEmit = _clock.now();
    final model = _build();
    _view?.render(model);
  }
}
