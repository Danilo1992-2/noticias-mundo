import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/data/feeds/feed_parser.dart';

void main() {
  const parser = FeedParser();
  final base = Uri.parse('https://site.test/rss');

  test('RSS 2.0 com media:content, enclosure e img na descrição', () {
    const xml = '''<?xml version="1.0"?>
<rss version="2.0" xmlns:media="http://search.yahoo.com/mrss/" xmlns:content="http://purl.org/rss/1.0/modules/content/">
<channel><title>X</title><atom:link xmlns:atom="http://www.w3.org/2005/Atom" href="https://site.test/rss" rel="self"/>
<item>
  <title><![CDATA[Primeira &amp; única]]></title>
  <link>https://site.test/a?utm_source=rss</link>
  <description><![CDATA[<p>Resumo <b>em</b> HTML</p>]]></description>
  <pubDate>Wed, 10 Dec 2026 12:00:00 GMT</pubDate>
  <media:content url="https://img.test/small.jpg" medium="image" width="200"/>
  <media:content url="https://img.test/big.jpg" medium="image" width="1200"/>
</item>
<item>
  <title>Segunda</title>
  <link>/relativa</link>
  <enclosure url="https://img.test/e.png" type="image/png" length="1"/>
</item>
<item>
  <title>Terceira</title>
  <guid isPermaLink="true">https://site.test/c</guid>
  <description>&lt;img src="https://img.test/1x1.gif" width="1"&gt;&lt;img src="/d.jpg"&gt; texto</description>
</item>
</channel></rss>''';
    final items = parser.parse(xml, base);
    expect(items, hasLength(3));
    expect(items[0].title, 'Primeira & única');
    expect(items[0].summary, 'Resumo em HTML');
    expect(items[0].imageUrl, 'https://img.test/big.jpg');
    expect(items[0].published, DateTime.utc(2026, 12, 10, 12));
    expect(items[1].link, 'https://site.test/relativa');
    expect(items[1].imageUrl, 'https://img.test/e.png');
    expect(items[2].link, 'https://site.test/c');
    expect(items[2].imageUrl, 'https://site.test/d.jpg');
  });

  test('Atom com link alternate e media:thumbnail', () {
    const xml = '''<feed xmlns="http://www.w3.org/2005/Atom" xmlns:media="http://search.yahoo.com/mrss/">
<entry>
  <title type="html">Título &lt;em&gt;Atom&lt;/em&gt;</title>
  <link rel="self" href="https://site.test/self"/>
  <link rel="alternate" href="https://site.test/post"/>
  <id>tag:1</id>
  <updated>2026-12-10T09:00:00-03:00</updated>
  <summary>Resumo</summary>
  <media:thumbnail url="https://img.test/t.jpg"/>
</entry></feed>''';
    final item = parser.parse(xml, base).single;
    expect(item.title, 'Título Atom');
    expect(item.link, 'https://site.test/post');
    expect(item.published, DateTime.utc(2026, 12, 10, 12));
    expect(item.imageUrl, 'https://img.test/t.jpg');
  });

  test('RSS 1.0 (RDF) com dc:date', () {
    const xml = '''<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#" xmlns="http://purl.org/rss/1.0/" xmlns:dc="http://purl.org/dc/elements/1.1/">
<channel rdf:about="https://site.test/"><title>DW</title></channel>
<item rdf:about="https://site.test/n1"><title>Notícia RDF</title><link>https://site.test/n1</link><dc:date>2026-12-10T12:00:00Z</dc:date></item>
</rdf:RDF>''';
    final item = parser.parse(xml, base).single;
    expect(item.title, 'Notícia RDF');
    expect(item.published, DateTime.utc(2026, 12, 10, 12));
  });

  test('Google News: tira o " - Veículo" do título e guarda o veículo', () {
    const xml = '''<rss><channel><item>
<title>Chuva alaga ruas - Folha BV</title>
<link>https://news.google.com/rss/articles/CBMiABC?oc=5</link>
<source url="https://folhabv.com.br">Folha BV</source>
<pubDate>Wed, 10 Dec 2026 12:00:00 GMT</pubDate>
</item></channel></rss>''';
    final item = parser.parse(xml, base).single;
    expect(item.title, 'Chuva alaga ruas');
    expect(item.publisher, 'Folha BV');
  });

  test('tolera entidades HTML e & sem escape', () {
    const xml = '<rss><channel><item><title>Rond&ocirc;nia &amp; Acre & Amapá&nbsp;hoje</title>'
        '<link>https://site.test/x?a=1&b=2</link></item></channel></rss>';
    final item = parser.parse(xml, base).single;
    expect(item.title, 'Rondônia & Acre & Amapá hoje');
    expect(item.link, 'https://site.test/x?a=1&b=2');
  });

  test('item sem fuso herda o fuso da data do canal', () {
    const xml = '<rss><channel><pubDate>Thu, 10 Dec 2026 16:33:08 -0500</pubDate>'
        '<item><title>A</title><link>https://site.test/a</link><pubDate>Thu, Dec 10 2026 04:08:52 PM</pubDate></item>'
        '</channel></rss>';
    expect(parser.parse(xml, base).single.published, DateTime.utc(2026, 12, 10, 21, 8, 52));
  });

  test('HTML no lugar de feed gera erro claro', () {
    expect(() => parser.parse('<!DOCTYPE html><html><body><p>oi</body></html>', base), throwsA(isA<FeedParseException>()));
  });
}
