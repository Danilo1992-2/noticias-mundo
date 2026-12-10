import 'models/article_content.dart';
import 'models/feed_item.dart';
import 'models/source.dart';

abstract interface class Clock {
  DateTime now();
}

class SystemClock implements Clock {
  const SystemClock();
  @override
  DateTime now() => DateTime.now();
}

/// Erro de rede ou de formato com mensagem amigável.
class FetchException implements Exception {
  const FetchException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// Baixa e interpreta o feed de uma fonte.
abstract interface class FeedLoader {
  Future<List<FeedItem>> load(Source source);
}

class FetchedPage {
  const FetchedPage({required this.finalUrl, required this.body});
  final Uri finalUrl;
  final String body;
}

abstract interface class PageFetcher {
  Future<FetchedPage> fetch(String url, {Duration timeout});
}

/// Extrai o texto da matéria a partir do HTML (estilo Readability).
abstract interface class ContentExtractor {
  Future<ArticleContent> extract(String html, Uri pageUrl);
}

/// Resolve links intermediários (ex.: Google News) para o endereço final.
abstract interface class LinkResolver {
  bool handles(String url);
  Future<String?> resolve(String url);
}

/// Tradução de texto. Implementação atual: ML Kit no aparelho.
abstract interface class Translator {
  bool supports(String language);
  Future<bool> isReady(String language);

  /// Prepara o par [language] → português (ex.: baixa modelos).
  Future<void> prepare(String language);

  Future<String> translate(String text, {required String from});
}

enum SpeechResult { completed, stopped, error }

/// Síntese de voz. Implementação atual: TTS do Android via flutter_tts.
abstract interface class SpeechEngine {
  /// Retorna false se a voz pt-BR não estiver disponível.
  Future<bool> init();

  /// Completa quando a fala termina, é interrompida por [stop] ou falha.
  Future<SpeechResult> speak(String text);

  Future<void> stop();

  /// 1.0 = velocidade normal.
  Future<void> setRate(double rate);

  /// Limite de caracteres por chamada a [speak].
  int get maxInputLength;

  Future<void> dispose();
}

abstract interface class ImagePrefetcher {
  Future<void> prefetch(List<String> urls);
}

abstract interface class LinkOpener {
  Future<bool> open(String url);
}
