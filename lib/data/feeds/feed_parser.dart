import 'package:html/parser.dart' as html_parser;
import 'package:xml/xml.dart';

import '../../core/date_parser.dart';
import '../../core/text_utils.dart';
import '../../core/url_utils.dart';
import '../../domain/models/feed_item.dart';

class FeedParseException implements Exception {
  const FeedParseException(this.message);
  final String message;
  @override
  String toString() => 'Feed inválido: $message';
}

/// Lê RSS 2.0, RSS 1.0 (RDF) e Atom. Dart puro, pode rodar em isolate.
class FeedParser {
  const FeedParser();

  List<FeedItem> parse(String body, Uri feedUri) {
    final doc = _parseXml(body);
    final root = doc.rootElement;
    final isAtom = root.localName == 'feed';
    final itemName = isAtom ? 'entry' : 'item';
    final zone = _channelOffset(isAtom ? root : (_child(root, 'channel') ?? root));
    final items = <FeedItem>[];
    for (final e in root.descendantElements) {
      if (e.localName != itemName) continue;
      final item = isAtom ? _atomEntry(e, feedUri, zone) : _rssItem(e, feedUri, zone);
      if (item != null) items.add(item);
    }
    if (items.isEmpty && !_looksLikeFeed(root)) {
      throw const FeedParseException('o endereço não retornou um feed RSS/Atom');
    }
    return items;
  }

  /// Fuso das datas do próprio canal: vale para itens cuja data vem sem fuso.
  Duration? _channelOffset(XmlElement channel) {
    for (final name in const ['lastBuildDate', 'pubDate', 'updated', 'date']) {
      final offset = feedDateOffset(_childText(channel, name));
      if (offset != null) return offset;
    }
    return null;
  }

  bool _looksLikeFeed(XmlElement root) => const {'rss', 'RDF', 'feed', 'channel'}.contains(root.localName);

  XmlDocument _parseXml(String body) {
    final start = body.indexOf('<');
    if (start < 0) throw const FeedParseException('resposta vazia');
    final text = body.substring(start);
    try {
      return XmlDocument.parse(text);
    } on XmlException {
      try {
        return XmlDocument.parse(sanitizeXml(text));
      } on XmlException catch (e) {
        throw FeedParseException(e.message);
      }
    }
  }

  FeedItem? _rssItem(XmlElement e, Uri base, Duration? zone) {
    final publisher = _publisher(e);
    var title = stripHtml(_childText(e, 'title'));
    final link = _rssLink(e, base);
    if (title.isEmpty || link == null) return null;
    if (publisher != null && title.endsWith(' - $publisher')) {
      title = title.substring(0, title.length - publisher.length - 3).trim();
    }
    final descriptionHtml = _childText(e, 'description') ?? _childText(e, 'summary');
    final contentHtml = _childText(e, 'encoded');
    return FeedItem(
      title: truncate(title, 400),
      link: link,
      guid: _childText(e, 'guid'),
      summary: _summary(descriptionHtml ?? contentHtml, title),
      imageUrl: _image(e, [descriptionHtml, contentHtml], base),
      published: _date(e, zone),
      publisher: publisher,
    );
  }

  FeedItem? _atomEntry(XmlElement e, Uri base, Duration? zone) {
    final title = stripHtml(_childText(e, 'title'));
    String? link;
    for (final l in _children(e, 'link')) {
      final rel = l.getAttribute('rel');
      final href = l.getAttribute('href');
      if (href != null && (rel == null || rel == 'alternate')) {
        link = resolveUrl(href, base);
        break;
      }
    }
    link ??= _children(e, 'link').map((l) => resolveUrl(l.getAttribute('href'), base)).nonNulls.firstOrNull;
    if (title.isEmpty || link == null) return null;
    final summaryHtml = _childText(e, 'summary');
    final contentHtml = _childText(e, 'content');
    return FeedItem(
      title: truncate(title, 400),
      link: link,
      guid: _childText(e, 'id'),
      summary: _summary(summaryHtml ?? contentHtml, title),
      imageUrl: _image(e, [summaryHtml, contentHtml], base),
      published: _date(e, zone),
      publisher: _publisher(e),
    );
  }

  String? _rssLink(XmlElement e, Uri base) {
    final orig = _childText(e, 'origLink');
    if (orig != null) return resolveUrl(orig, base);
    for (final l in _children(e, 'link')) {
      final text = l.innerText.trim();
      if (text.isNotEmpty) return resolveUrl(text, base);
      final href = l.getAttribute('href');
      if (href != null && l.getAttribute('rel') != 'self') return resolveUrl(href, base);
    }
    final guid = _child(e, 'guid');
    if (guid != null && guid.getAttribute('isPermaLink') != 'false') {
      final g = guid.innerText.trim();
      if (g.startsWith('http')) return g;
    }
    final about = e.attributes.where((a) => a.localName == 'about').firstOrNull?.value;
    return resolveUrl(about, base);
  }

  String? _publisher(XmlElement e) {
    final source = _child(e, 'source');
    if (source == null) return null;
    final title = _childText(source, 'title');
    final text = stripHtml(title ?? source.innerText);
    return text.isEmpty ? null : text;
  }

  String? _summary(String? html, String title) {
    final text = stripHtml(html);
    if (text.isEmpty || text == title) return null;
    return truncate(text, 600);
  }

  DateTime? _date(XmlElement e, Duration? zone) {
    for (final name in const ['pubDate', 'published', 'date', 'updated', 'issued', 'modified']) {
      final d = parseFeedDate(_childText(e, name), defaultOffset: zone);
      if (d != null) return d;
    }
    return null;
  }

  String? _image(XmlElement e, List<String?> htmlParts, Uri base) {
    String? best;
    var bestWidth = -1;
    void consider(String? url, {int width = 0}) {
      final resolved = resolveUrl(url, base);
      if (resolved == null || _isTracker(resolved)) return;
      if (width > bestWidth) {
        best = resolved;
        bestWidth = width;
      }
    }

    // media:content (inclusive dentro de media:group)
    for (final m in e.descendantElements.where((d) => d.localName == 'content' && d.getAttribute('url') != null)) {
      final medium = m.getAttribute('medium');
      final type = m.getAttribute('type') ?? '';
      final url = m.getAttribute('url')!;
      if (medium == 'image' || type.startsWith('image') || (medium == null && type.isEmpty && _looksLikeImage(url))) {
        consider(url, width: int.tryParse(m.getAttribute('width') ?? '') ?? 1);
      }
    }
    if (best != null) return best;
    for (final t in e.descendantElements.where((d) => d.localName == 'thumbnail')) {
      consider(t.getAttribute('url') ?? t.innerText.trim(), width: int.tryParse(t.getAttribute('width') ?? '') ?? 1);
    }
    if (best != null) return best;
    for (final enc in _children(e, 'enclosure')) {
      final url = enc.getAttribute('url');
      final type = enc.getAttribute('type') ?? '';
      if (url != null && (type.startsWith('image') || _looksLikeImage(url))) consider(url);
    }
    if (best != null) return best;
    final image = _child(e, 'image');
    if (image != null) {
      consider(_childText(image, 'url') ?? image.getAttribute('href') ?? image.innerText.trim());
      if (best != null) return best;
    }
    for (final html in htmlParts) {
      if (html == null || !html.contains('<img')) continue;
      for (final m in RegExp(r'''<img[^>]+?src\s*=\s*["']([^"']+)["'][^>]*>''', caseSensitive: false).allMatches(html)) {
        final tag = m[0]!;
        if (RegExp(r'''(width|height)\s*=\s*["']?1["'\s>]''').hasMatch(tag)) continue;
        consider(m[1]!.replaceAll('&amp;', '&'));
        if (best != null) return best;
      }
    }
    return best;
  }

  static bool _looksLikeImage(String url) =>
      RegExp(r'\.(jpe?g|png|webp|gif|avif)(\?|$)', caseSensitive: false).hasMatch(url);

  static bool _isTracker(String url) =>
      RegExp(r'feedburner|feeds\.feedblitz|pixel|tracking|/1x1|spacer\.gif|blank\.gif', caseSensitive: false)
          .hasMatch(url);

  static XmlElement? _child(XmlElement e, String localName) =>
      e.childElements.where((c) => c.localName == localName).firstOrNull;

  static Iterable<XmlElement> _children(XmlElement e, String localName) =>
      e.childElements.where((c) => c.localName == localName);

  static String? _childText(XmlElement e, String localName) {
    final c = _child(e, localName);
    if (c == null) return null;
    final t = c.innerText.trim();
    return t.isEmpty ? null : t;
  }
}

final _entity = RegExp(r'&([a-zA-Z][a-zA-Z0-9]*);');
final _bareAmp = RegExp(r'&(?!(?:[a-zA-Z][a-zA-Z0-9]*|#\d+|#x[0-9a-fA-F]+);)');
final _controlChars = RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]');
const _xmlEntities = {'amp', 'lt', 'gt', 'quot', 'apos'};
final _entityCache = <String, String>{};

/// Corrige problemas comuns de feeds mal formados: entidades HTML (&nbsp;,
/// &ocirc;...), "&" sem escape e caracteres de controle.
String sanitizeXml(String text) {
  var s = text.replaceAll(_controlChars, '');
  s = s.replaceAllMapped(_entity, (m) {
    final name = m[1]!;
    if (_xmlEntities.contains(name)) return m[0]!;
    final decoded = _entityCache.putIfAbsent(name, () {
      final t = html_parser.parseFragment('&$name;').text ?? '';
      return t == '&$name;' ? '' : t;
    });
    return decoded.isEmpty ? '&amp;$name;' : '&#${decoded.runes.first};';
  });
  return s.replaceAll(_bareAmp, '&amp;');
}
