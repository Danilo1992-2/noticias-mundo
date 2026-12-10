enum SourceType { veiculo, agregador }

enum FetchStatus { unknown, ok, error }

/// Fonte de notícias (feed RSS/Atom) e sua classificação geográfica.
class Source {
  const Source({
    required this.id,
    required this.nome,
    required this.url,
    required this.idioma,
    required this.tipo,
    this.alcance,
    this.continente,
    this.pais,
    this.regiao,
    this.estado,
    this.cidade,
    this.vistoNaBusca = false,
    this.ativo = true,
    this.obs,
    this.ultimoStatus = FetchStatus.unknown,
    this.ultimoErro,
    this.atualizadoEm,
  });

  final int id;
  final String nome;
  final String url;
  final String idioma;
  final SourceType tipo;
  final String? alcance;
  final String? continente;
  final String? pais;
  final String? regiao;
  final String? estado;
  final String? cidade;
  final bool vistoNaBusca;
  final bool ativo;
  final String? obs;
  final FetchStatus ultimoStatus;
  final String? ultimoErro;
  final DateTime? atualizadoEm;

  bool get isAggregator => tipo == SourceType.agregador;

  Source copyWith({bool? ativo, FetchStatus? ultimoStatus, String? ultimoErro}) => Source(
        id: id,
        nome: nome,
        url: url,
        idioma: idioma,
        tipo: tipo,
        alcance: alcance,
        continente: continente,
        pais: pais,
        regiao: regiao,
        estado: estado,
        cidade: cidade,
        vistoNaBusca: vistoNaBusca,
        ativo: ativo ?? this.ativo,
        obs: obs,
        ultimoStatus: ultimoStatus ?? this.ultimoStatus,
        ultimoErro: ultimoErro ?? this.ultimoErro,
        atualizadoEm: atualizadoEm,
      );
}
