import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../../core/charset.dart';
import '../../domain/ports.dart';

/// Cliente HTTP do app: timeout, limite de tamanho, charset e erros amigáveis.
class HttpFetcher implements PageFetcher {
  HttpFetcher({http.Client? client})
      : _client = client ??
            IOClient(HttpClient()
              ..connectionTimeout = const Duration(seconds: 10)
              ..idleTimeout = const Duration(seconds: 15));

  /// User-Agent de navegador Android com identificação do app.
  static const userAgent =
      'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/131.0.0.0 Mobile Safari/537.36 MundoNews/1.0';

  static const imageHeaders = {'User-Agent': userAgent};

  static const _feedAccept = 'application/rss+xml, application/atom+xml, application/xml;q=0.9, text/xml;q=0.9, */*;q=0.8';
  static const _htmlAccept = 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8';
  static const _maxBytes = 8 * 1024 * 1024;

  final http.Client _client;

  @override
  Future<FetchedPage> fetch(String url, {Duration timeout = const Duration(seconds: 20)}) =>
      _get(url, timeout: timeout, accept: _htmlAccept);

  Future<FetchedPage> fetchFeed(String url, {Duration timeout = const Duration(seconds: 15)}) =>
      _get(url, timeout: timeout, accept: _feedAccept);

  Future<FetchedPage> _get(String url, {required Duration timeout, required String accept}) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) throw FetchException('Endereço inválido: $url');
    final request = http.Request('GET', uri)
      ..followRedirects = true
      ..maxRedirects = 10
      ..headers.addAll({
        'User-Agent': userAgent,
        'Accept': accept,
        'Accept-Language': 'pt-BR,pt;q=0.9,en;q=0.8',
      });
    try {
      final response = await _client.send(request).timeout(timeout);
      final bytes = await _readLimited(response.stream).timeout(timeout);
      if (response.statusCode >= 400) {
        throw FetchException('HTTP ${response.statusCode}', statusCode: response.statusCode);
      }
      final finalUrl = response is http.BaseResponseWithUrl ? (response as http.BaseResponseWithUrl).url : uri;
      return FetchedPage(
        finalUrl: finalUrl,
        body: decodeBody(bytes, contentType: response.headers['content-type']),
      );
    } on TimeoutException {
      throw FetchException('Tempo esgotado (${timeout.inSeconds} s)');
    } on SocketException catch (e) {
      throw FetchException('Sem conexão: ${e.osError?.message ?? e.message}');
    } on HandshakeException {
      throw const FetchException('Erro de certificado/TLS');
    } on http.ClientException catch (e) {
      throw FetchException('Falha de rede: ${e.message}');
    } on HttpException catch (e) {
      throw FetchException('Falha HTTP: ${e.message}');
    }
  }

  Future<Uint8List> _readLimited(Stream<List<int>> stream) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      builder.add(chunk);
      if (builder.length > _maxBytes) throw const FetchException('Resposta grande demais');
    }
    return builder.takeBytes();
  }

  void close() => _client.close();
}
