enum ReadAloudState { idle, playing, paused }

const speedOptions = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

/// "1,0×", "1,25×"…
String speedLabel(double speed) {
  final text = speed == speed.roundToDouble() ? speed.toStringAsFixed(1) : speed.toString();
  return '${text.replaceAll('.', ',')}×';
}

class ReadAloudViewModel {
  const ReadAloudViewModel({
    this.state = ReadAloudState.idle,
    this.current,
    this.total = 0,
    this.speed = 1.0,
    this.preparing = false,
  });

  final ReadAloudState state;

  /// Índice (em speechTexts) do trecho sendo lido; null quando parado.
  final int? current;
  final int total;
  final double speed;

  /// Inicializando a voz (o primeiro play pode demorar um pouco).
  final bool preparing;

  bool get available => total > 0;
  bool get playing => state == ReadAloudState.playing;
  bool get canGoBack => current != null && current! > 0;
  bool get canGoForward => current != null && current! < total - 1;

  String get speedText => speedLabel(speed);

  String get positionLabel => current == null ? '' : '${current! + 1}/$total';
}

abstract interface class ReadAloudView {
  void renderReadAloud(ReadAloudViewModel model);
  void showMessage(String message);
}
