import '../../core/languages.dart';
import '../../core/relative_time.dart';
import '../../domain/models/article.dart';
import 'countries.dart';

/// Dados já formatados para um card de matéria.
class ArticleCardVm {
  const ArticleCardVm({
    required this.id,
    required this.title,
    required this.source,
    required this.place,
    required this.date,
    this.via,
    this.imageUrl,
    this.favorite = false,
    this.awaitingTranslation = false,
    this.languageTag,
  });

  factory ArticleCardVm.from(Article a, DateTime now) {
    final translated = a.tituloTraduzido != null;
    final needsTranslation = !isPortuguese(a.idioma);
    final flag = flagOf(a.pais);
    final placeName = a.cidade ?? a.pais ?? '';
    return ArticleCardVm(
      id: a.id,
      title: a.displayTitle,
      source: a.sourceIsAggregator ? (a.veiculoOrigem ?? a.sourceName) : a.sourceName,
      via: a.sourceIsAggregator ? 'via Google News' : null,
      place: [if (flag.isNotEmpty) flag, if (placeName.isNotEmpty) placeName].join(' '),
      date: formatRelative(a.publicadoEm, now),
      imageUrl: a.imagemUrl,
      favorite: a.favorito,
      awaitingTranslation: needsTranslation && !translated,
      languageTag: needsTranslation ? primaryLanguage(a.idioma).toUpperCase() : null,
    );
  }

  final int id;
  final String title;
  final String source;
  final String? via;
  final String place;
  final String date;
  final String? imageUrl;
  final bool favorite;

  /// Título ainda no idioma original, aguardando tradução.
  final bool awaitingTranslation;
  final String? languageTag;
}
