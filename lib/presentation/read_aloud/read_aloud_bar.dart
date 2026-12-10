import 'package:material_ui/material_ui.dart';

import 'read_aloud_contract.dart';

/// Barra inferior do leitor em voz: anterior, play/pausa, próximo, parar e
/// velocidade.
class ReadAloudBar extends StatelessWidget {
  const ReadAloudBar({
    super.key,
    required this.model,
    required this.onTogglePlay,
    required this.onStop,
    required this.onPrevious,
    required this.onNext,
    required this.onSpeed,
  });

  final ReadAloudViewModel model;
  final VoidCallback onTogglePlay;
  final VoidCallback onStop;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<double> onSpeed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = switch (model.state) {
      ReadAloudState.idle => model.preparing ? 'Preparando a voz…' : 'Ouvir a matéria',
      ReadAloudState.playing => 'Lendo ${model.positionLabel}',
      ReadAloudState.paused => 'Pausado em ${model.positionLabel}',
    };
    return Material(
      color: scheme.surfaceContainer,
      elevation: 3,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(children: [
            IconButton(
              tooltip: 'Trecho anterior',
              icon: const Icon(Icons.skip_previous_rounded),
              onPressed: model.canGoBack ? onPrevious : null,
            ),
            SizedBox.square(
              dimension: 52,
              child: IconButton.filled(
                tooltip: model.playing ? 'Pausar' : 'Ouvir',
                iconSize: 30,
                onPressed: model.preparing ? null : onTogglePlay,
                icon: model.preparing
                    ? SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: scheme.onPrimary),
                      )
                    : Icon(model.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
              ),
            ),
            IconButton(
              tooltip: 'Próximo trecho',
              icon: const Icon(Icons.skip_next_rounded),
              onPressed: model.canGoForward ? onNext : null,
            ),
            IconButton(
              tooltip: 'Parar',
              icon: const Icon(Icons.stop_rounded),
              onPressed: model.state == ReadAloudState.idle ? null : onStop,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            PopupMenuButton<double>(
              tooltip: 'Velocidade da voz',
              initialValue: model.speed,
              onSelected: onSpeed,
              itemBuilder: (_) => [
                for (final s in speedOptions) PopupMenuItem(value: s, child: Text(speedLabel(s))),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.speed_rounded, size: 18, color: scheme.onSecondaryContainer),
                  const SizedBox(width: 4),
                  Text(
                    model.speedText,
                    style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSecondaryContainer),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
