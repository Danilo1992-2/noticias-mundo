import '../../domain/models/article_content.dart';

enum ArticleStatus { loading, ready, paywall, failed }

class ArticleBlockVm {
  const ArticleBlockVm({required this.type, this.text, this.src, this.pending = false, this.speechIndex});

  final BlockType type;
  final String? text;
  final String? src;

  /// Tradução deste bloco ainda não chegou (mostra o original esmaecido).
  final bool pending;

  /// Posição na lista de falas do leitor em voz (0 = título); null se não é lido.
  final int? speechIndex;
}

class ArticleViewModel {
  const ArticleViewModel({
    this.status = ArticleStatus.loading,
    this.progressLabel,
    this.title = '',
    this.source = '',
    this.via,
    this.place = '',
    this.date = '',
    this.leadImage,
    this.blocks = const [],
    this.summary,
    this.failureReason,
    this.favorite = false,
    this.canShowOriginal = false,
    this.showingOriginal = false,
    this.translationLabel,
    this.translating = false,
    this.speechTexts = const [],
  });

  final ArticleStatus status;
  final String? progressLabel;
  final String title;
  final String source;
  final String? via;
  final String place;
  final String date;
  final String? leadImage;
  final List<ArticleBlockVm> blocks;

  /// Resumo do feed (traduzido quando possível) para paywall/falha.
  final String? summary;
  final String? failureReason;
  final bool favorite;
  final bool canShowOriginal;
  final bool showingOriginal;
  final String? translationLabel;
  final bool translating;

  /// Textos em pt-BR para o leitor em voz (título primeiro). Vazio enquanto
  /// a tradução não termina.
  final List<String> speechTexts;
}

abstract interface class ArticleView {
  void render(ArticleViewModel model);
  void showMessage(String message);
}
