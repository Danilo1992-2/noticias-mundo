import 'package:material_ui/material_ui.dart';

import '../../di.dart';
import '../../domain/models/article_content.dart';
import '../read_aloud/read_aloud_bar.dart';
import '../read_aloud/read_aloud_contract.dart';
import '../read_aloud/read_aloud_presenter.dart';
import '../widgets/net_image.dart';
import 'article_contract.dart';
import 'article_presenter.dart';

class ArticlePage extends StatefulWidget {
  const ArticlePage({super.key, required this.articleId});
  final int articleId;

  @override
  State<ArticlePage> createState() => _ArticlePageState();
}

class _ArticlePageState extends State<ArticlePage> implements ArticleView, ReadAloudView {
  late final AppDependencies _deps = DependenciesScope.of(context);
  late final ReadAloudPresenter _reader = _deps.createReadAloudPresenter();
  late final ArticlePresenter _presenter = _deps.createArticlePresenter(onSpeechTextsChanged: _reader.load);
  ArticleViewModel _model = const ArticleViewModel();
  ReadAloudViewModel _reading = const ReadAloudViewModel();

  /// Um GlobalKey por trecho lido em voz, para rolar até o trecho atual.
  final _speechKeys = <int, GlobalKey>{};

  GlobalKey _keyFor(int speechIndex) => _speechKeys.putIfAbsent(speechIndex, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _reader.attach(this);
    _reader.start();
    _presenter.attach(this);
    _presenter.start(widget.articleId);
  }

  @override
  void dispose() {
    _reader.dispose();
    _presenter.detach();
    super.dispose();
  }

  @override
  void render(ArticleViewModel model) {
    if (mounted) setState(() => _model = model);
  }

  @override
  void renderReadAloud(ReadAloudViewModel model) {
    if (!mounted) return;
    final previous = _reading.current;
    setState(() => _reading = model);
    final current = model.current;
    if (current != null && current != previous) _scrollTo(current);
  }

  void _scrollTo(int speechIndex) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _speechKeys[speechIndex]?.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0.2,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    });
  }

  bool _isReading(int? speechIndex) => speechIndex != null && speechIndex == _reading.current;

  @override
  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lead = _model.leadImage;
    return Scaffold(
      bottomNavigationBar: _reading.available
          ? ReadAloudBar(
              model: _reading,
              onTogglePlay: _reader.togglePlay,
              onStop: _reader.stop,
              onPrevious: _reader.previous,
              onNext: _reader.next,
              onSpeed: _reader.setSpeed,
            )
          : null,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: lead != null ? 260 : null,
            flexibleSpace: lead != null
                ? FlexibleSpaceBar(
                    background: Stack(fit: StackFit.expand, children: [
                      NetImage(lead, memCacheWidth: 1200),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.center,
                            colors: [Color(0x88000000), Color(0x00000000)],
                          ),
                        ),
                      ),
                    ]),
                  )
                : null,
            leading: lead != null
                ? IconButton(
                    style: _overImage,
                    tooltip: 'Voltar',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.of(context).maybePop(),
                  )
                : null,
            actions: [
              IconButton(
                style: lead != null ? _overImage : null,
                tooltip: _model.favorite ? 'Remover dos favoritos' : 'Favoritar',
                icon: Icon(_model.favorite ? Icons.bookmark : Icons.bookmark_border),
                onPressed: _presenter.toggleFavorite,
              ),
              const SizedBox(width: 4),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            // Column (e não SliverList) para que todos os trechos existam e o
            // destaque da leitura em voz possa rolar até qualquer um deles.
            sliver: SliverToBoxAdapter(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Meta(model: _model),
              const SizedBox(height: 10),
              SpeechHighlight(
                key: _keyFor(0),
                active: _isReading(0),
                child: Text(
                  _model.title,
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.25),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (_model.canShowOriginal)
                  OutlinedButton.icon(
                    onPressed: _model.status == ArticleStatus.loading ? null : _presenter.toggleOriginal,
                    icon: const Icon(Icons.translate, size: 18),
                    label: Text(_model.showingOriginal ? 'Ver tradução' : 'Ver original'),
                  ),
                FilledButton.tonalIcon(
                  onPressed: _presenter.openInBrowser,
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Abrir no site'),
                ),
              ]),
              if (_model.translationLabel != null) ...[
                const SizedBox(height: 10),
                _TranslationNote(model: _model),
              ],
              const SizedBox(height: 8),
              const Divider(),
              const SizedBox(height: 8),
              ..._content(theme),
            ])),
          ),
        ],
      ),
    );
  }

  List<Widget> _content(ThemeData theme) {
    switch (_model.status) {
      case ArticleStatus.loading:
        return [
          const SizedBox(height: 40),
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 16),
          Center(child: Text(_model.progressLabel ?? 'Carregando…', style: theme.textTheme.bodyMedium)),
        ];
      case ArticleStatus.ready:
        return [
          for (final b in _model.blocks)
            _Block(
              key: b.speechIndex == null ? null : _keyFor(b.speechIndex!),
              block: b,
              highlighted: _isReading(b.speechIndex),
            ),
        ];
      case ArticleStatus.paywall:
      case ArticleStatus.failed:
        final paywall = _model.status == ArticleStatus.paywall;
        return [
          Card(
            color: theme.colorScheme.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(paywall ? Icons.lock_outline : Icons.error_outline, color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    paywall
                        ? 'Esta matéria é exclusiva para assinantes. Abaixo está o resumo do feed; para ler tudo, abra no site.'
                        : '${_model.failureReason ?? 'Não foi possível carregar a matéria.'} Abaixo está o resumo do feed.',
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          SpeechHighlight(
            key: _keyFor(1),
            active: _model.summary != null && _isReading(1),
            child: Text(
              _model.summary ?? 'Sem resumo no feed. Use "Abrir no site" para ler a matéria.',
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.6, fontSize: 17),
            ),
          ),
          if (!paywall) ...[
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _presenter.retry,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar de novo'),
              ),
            ),
          ],
        ];
    }
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.model});
  final ArticleViewModel model;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return Text.rich(
      TextSpan(children: [
        TextSpan(
          text: model.source,
          style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w700),
        ),
        if (model.via != null) TextSpan(text: '  ${model.via}', style: muted),
        if (model.place.isNotEmpty) TextSpan(text: '  ·  ${model.place}', style: muted),
        if (model.date.isNotEmpty) TextSpan(text: '  ·  ${model.date}', style: muted),
      ]),
      style: theme.textTheme.labelLarge,
    );
  }
}

class _TranslationNote extends StatelessWidget {
  const _TranslationNote({required this.model});
  final ArticleViewModel model;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(children: [
      if (model.translating)
        const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
      else
        Icon(Icons.g_translate, size: 16, color: theme.colorScheme.onSurfaceVariant),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          model.translationLabel!,
          style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
    ]);
  }
}

class _Block extends StatelessWidget {
  const _Block({super.key, required this.block, this.highlighted = false});
  final ArticleBlockVm block;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyLarge?.copyWith(height: 1.6, fontSize: 17.5);
    final Widget child = switch (block.type) {
      BlockType.paragraph => Text(block.text ?? '', style: body),
      BlockType.heading => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(block.text ?? '', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        ),
      BlockType.quote => Container(
          padding: const EdgeInsets.only(left: 14),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: theme.colorScheme.primary, width: 3))),
          child: Text(block.text ?? '', style: body?.copyWith(fontStyle: FontStyle.italic)),
        ),
      BlockType.listItem => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('•  ', style: body),
          Expanded(child: Text(block.text ?? '', style: body)),
        ]),
      BlockType.image => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 120),
              child: NetImage(block.src!, fit: BoxFit.fitWidth, memCacheWidth: 1200),
            ),
          ),
          if (block.text != null && block.text!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                block.text!,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
        ]),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Opacity(
        opacity: block.pending ? 0.55 : 1,
        child: SpeechHighlight(active: highlighted, child: child),
      ),
    );
  }
}

/// Fundo destacado atrás do trecho sendo lido em voz. Pinta além das bordas
/// do texto (sobre a margem da página) para o texto não se mover.
class SpeechHighlight extends StatelessWidget {
  const SpeechHighlight({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(
        left: -10,
        right: -10,
        top: -6,
        bottom: -6,
        child: IgnorePointer(
          child: AnimatedOpacity(
            opacity: active ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
                border: Border(left: BorderSide(color: scheme.primary, width: 3)),
              ),
            ),
          ),
        ),
      ),
      child,
    ]);
  }
}

/// Botões sobre a foto de capa: círculo escuro translúcido para não sumirem
/// em fotos claras (e continuarem legíveis com a barra recolhida).
final _overImage = IconButton.styleFrom(
  backgroundColor: const Color(0x73000000),
  foregroundColor: const Color(0xFFFFFFFF),
);
