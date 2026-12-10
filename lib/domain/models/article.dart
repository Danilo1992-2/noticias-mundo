/// Matéria armazenada, já com dados da fonte e tradução do título.
class Article {
  const Article({
    required this.id,
    required this.sourceId,
    required this.url,
    required this.titulo,
    required this.idioma,
    required this.publicadoEm,
    required this.sourceName,
    this.resumo,
    this.imagemUrl,
    this.veiculoOrigem,
    this.pais,
    this.cidade,
    this.sourceIsAggregator = false,
    this.tituloTraduzido,
    this.favorito = false,
  });

  final int id;
  final int sourceId;
  final String url;
  final String titulo;
  final String? resumo;
  final String? imagemUrl;
  final String? veiculoOrigem;
  final String idioma;
  final DateTime publicadoEm;
  final String sourceName;
  final String? pais;
  final String? cidade;
  final bool sourceIsAggregator;
  final String? tituloTraduzido;
  final bool favorito;

  String get displayTitle => tituloTraduzido ?? titulo;

  Article copyWith({String? tituloTraduzido, bool? favorito, String? imagemUrl}) => Article(
        id: id,
        sourceId: sourceId,
        url: url,
        titulo: titulo,
        resumo: resumo,
        imagemUrl: imagemUrl ?? this.imagemUrl,
        veiculoOrigem: veiculoOrigem,
        idioma: idioma,
        publicadoEm: publicadoEm,
        sourceName: sourceName,
        pais: pais,
        cidade: cidade,
        sourceIsAggregator: sourceIsAggregator,
        tituloTraduzido: tituloTraduzido ?? this.tituloTraduzido,
        favorito: favorito ?? this.favorito,
      );
}
