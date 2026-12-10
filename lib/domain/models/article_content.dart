import 'dart:convert';

enum BlockType { paragraph, heading, image, quote, listItem }

/// Bloco do texto em modo leitura.
class ContentBlock {
  const ContentBlock.paragraph(String this.text)
      : type = BlockType.paragraph,
        src = null;
  const ContentBlock.heading(String this.text)
      : type = BlockType.heading,
        src = null;
  const ContentBlock.quote(String this.text)
      : type = BlockType.quote,
        src = null;
  const ContentBlock.listItem(String this.text)
      : type = BlockType.listItem,
        src = null;
  const ContentBlock.image(String this.src, {String? caption})
      : type = BlockType.image,
        text = caption;
  const ContentBlock._(this.type, this.text, this.src);

  final BlockType type;

  /// Texto do bloco; para imagens, a legenda.
  final String? text;
  final String? src;

  bool get isText => type != BlockType.image;
  bool get hasText => text != null && text!.trim().isNotEmpty;

  ContentBlock withText(String? newText) => ContentBlock._(type, newText, src);

  Map<String, dynamic> toMap() => {
        't': type.name,
        if (text != null) 'x': text,
        if (src != null) 's': src,
      };

  static ContentBlock fromMap(Map<String, dynamic> m) => ContentBlock._(
        BlockType.values.byName(m['t'] as String),
        m['x'] as String?,
        m['s'] as String?,
      );

  @override
  bool operator ==(Object other) =>
      other is ContentBlock && other.type == type && other.text == text && other.src == src;

  @override
  int get hashCode => Object.hash(type, text, src);

  @override
  String toString() => 'ContentBlock(${type.name}, ${text ?? src})';
}

enum ContentStatus { ok, paywall, failed }

/// Resultado da extração da matéria completa.
class ArticleContent {
  const ArticleContent({
    required this.status,
    this.finalUrl,
    this.blocks = const [],
    this.leadImage,
    this.reason,
    this.alternateUrl,
  });

  const ArticleContent.failed(String this.reason, {this.finalUrl, this.alternateUrl})
      : status = ContentStatus.failed,
        blocks = const [],
        leadImage = null;

  final ContentStatus status;
  final String? finalUrl;
  final List<ContentBlock> blocks;
  final String? leadImage;
  final String? reason;

  /// Outra versão da mesma página indicada pelo site (AMP), para tentar
  /// quando o texto não pôde ser extraído. Não é persistida.
  final String? alternateUrl;

  int get textLength => blocks.where((b) => b.isText).fold(0, (n, b) => n + (b.text?.length ?? 0));

  List<String> get imageUrls => [
        ?leadImage,
        for (final b in blocks)
          if (b.type == BlockType.image) b.src!,
      ];

  static String encodeBlocks(List<ContentBlock> blocks) => jsonEncode([for (final b in blocks) b.toMap()]);

  static List<ContentBlock> decodeBlocks(String? json) {
    if (json == null || json.isEmpty) return const [];
    final list = jsonDecode(json) as List<dynamic>;
    return [for (final m in list) ContentBlock.fromMap(m as Map<String, dynamic>)];
  }
}
