import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/data/reader/google_news.dart';
import 'package:mundonews/data/reader/readability_extractor.dart';
import 'package:mundonews/domain/models/article_content.dart';

const _lorem =
    'O governo anunciou nesta quarta-feira, em Brasília, um pacote de medidas para conter a alta dos preços, '
    'segundo o ministro, que falou a jornalistas depois de uma reunião longa, tensa e cheia de detalhes técnicos.';

String para(int i) => 'Parágrafo $i: $_lorem';

String page({String head = '', String body = ''}) => '''<!DOCTYPE html><html><head>
<meta property="og:image" content="https://cdn.test/lead.jpg?w=1200">$head</head>
<body>
<header class="site-header"><nav><a href="/">Início</a> <a href="/politica">Política</a></nav></header>
<div class="cookie-consent">Usamos cookies para melhorar sua experiência neste site.</div>
$body
<aside class="sidebar"><p>Mais lidas: um texto qualquer que não é a matéria, com vírgulas, várias, muitas.</p></aside>
<footer><p>© Jornal Teste — todos os direitos reservados, endereço, telefone, e-mail.</p></footer>
</body></html>''';

void main() {
  final url = Uri.parse('https://jornal.test/politica/materia.html');

  test('extrai parágrafos, intertítulo, figura e lista; descarta navegação e rodapé', () {
    final html = page(body: '''
<main><article class="materia">
  <h1>Título da matéria</h1>
  <figure><img src="https://cdn.test/lead.jpg?w=600" width="600"><figcaption>Foto de capa</figcaption></figure>
  <div class="texto">
    <p>$_lorem</p>
    <p>Segundo parágrafo, também longo, com dados, números, nomes e lugares, para ganhar pontos na avaliação.</p>
    <h2>Reação do mercado</h2>
    <p>${para(2)} <a href="/x">link curto</a></p>
    <figure class="foto"><img data-src="/img/grafico.png" src="data:image/gif;base64,R0lGOD"><figcaption>Gráfico dos preços</figcaption></figure>
    <ul><li>Primeira medida anunciada</li><li>Segunda medida anunciada</li></ul>
    <p>Leia também: outra matéria</p>
    <img src="https://cdn.test/pixel.gif" width="1" height="1">
    <p>${para(3)}</p>
  </div>
  <div class="related-news"><p>Relacionada: texto que não deveria aparecer, com vírgulas, várias, vírgulas.</p></div>
</article></main>''');
    final c = extractArticle(html, url);
    expect(c.status, ContentStatus.ok);
    expect(c.leadImage, 'https://cdn.test/lead.jpg?w=1200');
    final texts = c.blocks.where((b) => b.isText).map((b) => b.text!).toList();
    expect(texts.first, _lorem);
    expect(c.blocks.where((b) => b.type == BlockType.heading).single.text, 'Reação do mercado');
    expect(c.blocks.where((b) => b.type == BlockType.listItem).map((b) => b.text), ['Primeira medida anunciada', 'Segunda medida anunciada']);
    final images = c.blocks.where((b) => b.type == BlockType.image).toList();
    expect(images.single.src, 'https://jornal.test/img/grafico.png');
    expect(images.single.text, 'Gráfico dos preços');
    final all = texts.join(' ');
    for (final junk in ['Início', 'cookies', 'Mais lidas', 'direitos reservados', 'Relacionada', 'Leia também', 'Título da matéria']) {
      expect(all, isNot(contains(junk)), reason: junk);
    }
    expect(c.blocks.any((b) => b.src?.contains('pixel') ?? false), isFalse);
  });

  test('srcset escolhe a maior imagem e picture usa source', () {
    final html = page(body: '''
<article><div class="content">
  <p>${para(1)}</p><p>${para(2)}</p>
  <img srcset="https://cdn.test/a-320.jpg 320w, https://cdn.test/a-1024.jpg 1024w, https://cdn.test/a-640.jpg 640w" src="https://cdn.test/a-320.jpg">
  <picture><source srcset="https://cdn.test/b-800.webp 800w, https://cdn.test/b-1600.webp 1600w"><img src="https://cdn.test/b.jpg"></picture>
  <p>${para(3)}</p>
</div></article>''');
    final images = extractArticle(html, url).blocks.where((b) => b.type == BlockType.image).map((b) => b.src);
    expect(images, ['https://cdn.test/a-1024.jpg', 'https://cdn.test/b-1600.webp']);
  });

  test('paywall declarado no JSON-LD: não extrai o corpo', () {
    final ld = jsonEncode({
      '@context': 'https://schema.org',
      '@graph': [
        {'@type': 'NewsArticle', 'isAccessibleForFree': 'False', 'headline': 'X'},
      ],
    });
    final html = page(
      head: '<script type="application/ld+json">$ld</script>',
      body: '<article><p>${para(1)}</p><p>${para(2)}</p><p>${para(3)}</p></article>',
    );
    final c = extractArticle(html, url);
    expect(c.status, ContentStatus.paywall);
    expect(c.blocks, isEmpty);
    expect(c.leadImage, isNotNull);
  });

  test('texto curto com aviso de assinatura vira paywall; sem aviso vira falha', () {
    final paywalled = page(body: '<article><p>Começo da matéria.</p><div class="paywall">Assine para continuar lendo</div></article>');
    expect(extractArticle(paywalled, url).status, ContentStatus.paywall);
    final empty = page(body: '<div id="app"></div>');
    final failed = extractArticle(empty, url);
    expect(failed.status, ContentStatus.failed);
    expect(failed.reason, isNotNull);
  });

  test('usa articleBody do JSON-LD quando o HTML é montado por JavaScript', () {
    final body = List.generate(6, para).join('\n\n');
    final ld = jsonEncode({'@type': 'NewsArticle', 'articleBody': body, 'image': {'url': 'https://cdn.test/ld.jpg'}});
    final html = '<html><head><script type="application/ld+json">$ld</script></head><body><div id="root">Carregando…</div></body></html>';
    final c = extractArticle(html, url);
    expect(c.status, ContentStatus.ok);
    expect(c.blocks.where((b) => b.type == BlockType.paragraph), hasLength(6));
    expect(c.leadImage, 'https://cdn.test/ld.jpg');
  });

  test('subtítulo com classe "positiva" não esconde uma matéria curta', () {
    // Caso real (D24AM): o subtítulo fica no cabeçalho e ganha +25 pela
    // classe "blog-post", mais que um <article> curto e sem classe.
    final html = page(body: '''
<div class="wrap">
  <header><h1>Título</h1><div class="blog-post-subtitle"><p>${para(0)}</p></div></header>
  <article><p>${para(1)}</p><p>${para(2)}</p><p>${para(3)}</p></article>
</div>''');
    final c = extractArticle(html, url);
    expect(c.status, ContentStatus.ok);
    final texts = c.blocks.where((b) => b.isText).map((b) => b.text!).join(' ');
    for (final i in [1, 2, 3]) {
      expect(texts, contains('Parágrafo $i:'));
    }
  });

  test('página de vídeo sem texto explica o motivo', () {
    final byPath = extractArticle(page(body: '<div class="player"></div><p>Assista.</p>'), Uri.parse('https://tv.test/videos/abc'));
    expect(byPath.status, ContentStatus.failed);
    expect(byPath.reason, contains('vídeo'));

    final ld = jsonEncode({'@type': 'VideoObject', 'name': 'Clipe'});
    final byLd = extractArticle(page(head: '<script type="application/ld+json">$ld</script>', body: '<div></div>'), url);
    expect(byLd.reason, contains('vídeo'));

    final plain = extractArticle(page(body: '<div id="app"></div>'), url);
    expect(plain.reason, isNot(contains('vídeo')));
  });

  test('"Leia também" e listas de links soltas ficam de fora', () {
    final html = page(body: '''
<article><div class="texto">
  <p>${para(1)}</p>
  <h3>Leia também</h3>
  <div>• <a href="/a">Porto do Recife destaca personalidades e empresas</a><br>• <a href="/b">Recife terá agenda cultural no fim de semana</a></div>
  <h3>Memória do frevo</h3>
  <p>${para(2)}</p><p>${para(3)}</p>
</div></article>''');
    final c = extractArticle(html, url);
    final headings = c.blocks.where((b) => b.type == BlockType.heading).map((b) => b.text);
    expect(headings, ['Memória do frevo']);
    expect(c.blocks.where((b) => b.isText).map((b) => b.text).join(' '), isNot(contains('Porto do Recife')));
  });

  test('intertítulo em negrito no início do parágrafo vira título', () {
    final html = page(body: '''
<article><div class="texto">
  <p>${para(1)}</p>
  <p><strong>Memória do frevo</strong><br />
  ${para(2)}</p>
  <p><strong>Serviço</strong></p>
  <p>${para(3)}</p>
  <p><strong>Lead em negrito.</strong> ${para(4)}</p>
</div></article>''');
    final c = extractArticle(html, url);
    final summary = c.blocks
        .where((b) => b.text != null)
        .map((b) => b.type == BlockType.heading ? 'h:${b.text}' : 'p:${b.text!.split(':').first}')
        .toList();
    expect(summary, [
      'p:Parágrafo 1',
      'h:Memória do frevo',
      'p:Parágrafo 2',
      'h:Serviço',
      'p:Parágrafo 3',
      'p:Lead em negrito. Parágrafo 4',
    ]);
  });

  test('caixa de relacionadas dentro do corpo é ignorada', () {
    final html = page(body: '''
<article><div class="texto">
  <p>${para(1)}</p>
  <div class="dn_noticiasRelacionadas"><h2>Mais notícias</h2>
    <p>Texto de chamada para outra matéria que não faz parte desta reportagem.</p></div>
  <p>${para(2)}</p><p>${para(3)}</p>
</div></article>''');
    final c = extractArticle(html, url);
    final text = c.blocks.map((b) => b.text).join(' ');
    expect(text, isNot(contains('Mais notícias')));
    expect(text, isNot(contains('chamada para outra')));
    expect(text, contains(para(3)));
  });

  test('texto sem <p> (separado por <br>) vira parágrafos', () {
    final html = page(body: '<div class="post-body">${para(1)}<br><br>${para(2)}<br><br>${para(3)}</div>');
    final c = extractArticle(html, url);
    expect(c.status, ContentStatus.ok);
    expect(c.blocks.where((b) => b.type == BlockType.paragraph).length, greaterThanOrEqualTo(3));
  });

  group('Google News', () {
    String encode(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

    test('reconhece links de artigo', () {
      expect(GoogleNewsLinks.isGoogleNews('https://news.google.com/rss/articles/CBMiABC?oc=5'), isTrue);
      expect(GoogleNewsLinks.isGoogleNews('https://news.google.com/rss/search?q=x'), isFalse);
      expect(GoogleNewsLinks.isGoogleNews('https://g1.globo.com/a'), isFalse);
    });

    test('decodifica o formato antigo (URL dentro do id)', () {
      const target = 'https://www.folhabv.com.br/noticia/chuva-alaga-ruas-123.html';
      final id = encode([0x08, 0x13, 0x22, target.length, ...utf8.encode(target), 0xD2, 0x01, 0x00]);
      expect(GoogleNewsLinks.decode('https://news.google.com/rss/articles/$id?oc=5'), target);
    });

    test('formato novo retorna null (precisa da WebView)', () {
      final id = encode([0x08, 0x13, 0x22, 0x20, ...utf8.encode('AU_yqLOpaque0123456789abcdefghij')]);
      expect(GoogleNewsLinks.decode('https://news.google.com/rss/articles/$id'), isNull);
    });
  });
}
