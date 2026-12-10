import '../common/article_card_vm.dart';

class HomeViewModel {
  const HomeViewModel({
    this.filterLabel = 'Mundo',
    this.items = const [],
    this.loading = true,
    this.refreshing = false,
    this.progressDone = 0,
    this.progressTotal = 0,
    this.notice,
    this.emptyMessage,
  });

  final String filterLabel;
  final List<ArticleCardVm> items;

  /// Primeira leitura do banco ainda em andamento.
  final bool loading;
  final bool refreshing;
  final int progressDone;
  final int progressTotal;

  /// Aviso fixo no topo da lista (ex.: download de modelo de tradução).
  final String? notice;
  final String? emptyMessage;

  HomeViewModel copyWith({
    String? filterLabel,
    List<ArticleCardVm>? items,
    bool? loading,
    bool? refreshing,
    int? progressDone,
    int? progressTotal,
    String? Function()? notice,
    String? Function()? emptyMessage,
  }) =>
      HomeViewModel(
        filterLabel: filterLabel ?? this.filterLabel,
        items: items ?? this.items,
        loading: loading ?? this.loading,
        refreshing: refreshing ?? this.refreshing,
        progressDone: progressDone ?? this.progressDone,
        progressTotal: progressTotal ?? this.progressTotal,
        notice: notice != null ? notice() : this.notice,
        emptyMessage: emptyMessage != null ? emptyMessage() : this.emptyMessage,
      );
}

/// View passiva da lista: só desenha o modelo e repassa eventos ao presenter.
abstract interface class HomeView {
  void render(HomeViewModel model);
  void showMessage(String message);
  void openArticle(int articleId);
}
