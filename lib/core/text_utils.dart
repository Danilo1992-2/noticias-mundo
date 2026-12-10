import 'package:html/parser.dart' as html_parser;

/// Remove tags e decodifica entidades HTML, normalizando espaços.
String stripHtml(String? input) {
  if (input == null || input.isEmpty) return '';
  if (!input.contains('<') && !input.contains('&')) return normalizeSpaces(input);
  final fragment = html_parser.parseFragment(input);
  return normalizeSpaces(fragment.text ?? '');
}

String normalizeSpaces(String text) =>
    text.replaceAll(RegExp(r'[\s ​]+'), ' ').trim();

/// Chave para detectar títulos repetidos entre fontes.
String titleKey(String title) {
  final lower = title.toLowerCase();
  final buffer = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    buffer.write(_fold[ch] ?? ch);
  }
  return buffer
      .toString()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
}

const _fold = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ç': 'c', 'ñ': 'n',
};

String truncate(String text, int max) {
  if (text.length <= max) return text;
  final cut = text.substring(0, max);
  final space = cut.lastIndexOf(' ');
  return '${space > max * 0.6 ? cut.substring(0, space) : cut}…';
}

/// Divide em frases, preservando a pontuação final.
List<String> splitSentences(String text) {
  final normalized = normalizeSpaces(text);
  if (normalized.isEmpty) return const [];
  final matches = RegExp(r'[^.!?…]+(?:[.!?…]+["”’»)\]]*|$)\s*').allMatches(normalized);
  final sentences = <String>[];
  for (final m in matches) {
    final s = m[0]!.trim();
    if (s.isNotEmpty) sentences.add(s);
  }
  return sentences.isEmpty ? [normalized] : sentences;
}

/// Agrupa frases em trechos de até [maxLength] caracteres. Frases maiores que
/// o limite são quebradas em vírgulas ou, em último caso, em espaços.
List<String> chunkText(String text, int maxLength) {
  assert(maxLength >= 20);
  final chunks = <String>[];
  var current = StringBuffer();

  void flush() {
    final s = current.toString().trim();
    if (s.isNotEmpty) chunks.add(s);
    current = StringBuffer();
  }

  for (final sentence in splitSentences(text)) {
    for (final piece in _splitLong(sentence, maxLength)) {
      if (current.length + piece.length + 1 > maxLength) flush();
      if (current.isNotEmpty) current.write(' ');
      current.write(piece);
    }
  }
  flush();
  return chunks;
}

List<String> _splitLong(String sentence, int maxLength) {
  if (sentence.length <= maxLength) return [sentence];
  final parts = <String>[];
  var rest = sentence;
  while (rest.length > maxLength) {
    var cut = rest.lastIndexOf(RegExp(r'[,;:]\s'), maxLength);
    if (cut < maxLength ~/ 3) cut = rest.lastIndexOf(' ', maxLength);
    if (cut <= 0) cut = maxLength;
    final end = rest[cut] == ' ' ? cut : cut + 1;
    parts.add(rest.substring(0, end).trim());
    rest = rest.substring(end).trim();
  }
  if (rest.isNotEmpty) parts.add(rest);
  return parts;
}
