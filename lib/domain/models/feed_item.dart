/// Item lido de um feed, antes de ir para o banco.
class FeedItem {
  const FeedItem({
    required this.title,
    required this.link,
    this.guid,
    this.summary,
    this.imageUrl,
    this.published,
    this.publisher,
  });

  final String title;
  final String link;
  final String? guid;
  final String? summary;
  final String? imageUrl;
  final DateTime? published;

  /// Veículo original quando o feed é um agregador (ex.: `<source>` do Google News).
  final String? publisher;
}
