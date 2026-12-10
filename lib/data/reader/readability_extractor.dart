import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import '../../core/text_utils.dart';
import '../../core/url_utils.dart';
import '../../domain/models/article_content.dart';
import '../../domain/ports.dart';

/// Extrai o texto principal e as imagens de uma página de notícia, no estilo
/// do Readability (Mozilla). Paywall é respeitado: se a página declara que o
/// conteúdo é pago, nada do corpo é extraído.
class ReadabilityExtractor implements ContentExtractor {
  const ReadabilityExtractor({this.useIsolate = true});

  final bool useIsolate;

  @override
  Future<ArticleContent> extract(String html, Uri pageUrl) =>
      useIsolate ? Isolate.run(() => extractArticle(html, pageUrl)) : Future.value(extractArticle(html, pageUrl));
}

const _minTextLength = 250;

ArticleContent extractArticle(String html, Uri url) {
  final doc = html_parser.parse(html);
  final meta = _Meta.read(doc, url);
  final finalUrl = url.toString();

  if (meta.paywalled) {
    return ArticleContent(
      status: ContentStatus.paywall,
      finalUrl: finalUrl,
      leadImage: meta.image,
      reason: 'Matéria exclusiva para assinantes.',
    );
  }

  final body = doc.body;
  if (body == null) {
    return ArticleContent.failed('Página sem conteúdo.', finalUrl: finalUrl, alternateUrl: meta.alternate);
  }
  final hasVideo = meta.video || body.querySelector('video') != null || _videoPath.hasMatch(url.path);
  _prune(body);

  var blocks = _blocksFrom(_selectContent(body), url);
  if (_textLength(blocks) < _minTextLength) {
    // Como no Readability: classes "positivas" às vezes elegem um bloco curto
    // (subtítulo, chamada) e deixam a matéria de fora. Tenta sem esse peso.
    final retry = _blocksFrom(_selectContent(body, weightClasses: false), url);
    if (_textLength(retry) > _textLength(blocks)) blocks = retry;
  }

  final textLength = _textLength(blocks);
  final ldBody = meta.articleBody;
  if (textLength < 500 && ldBody != null && ldBody.length > textLength * 1.5) {
    final images = blocks.where((b) => b.type == BlockType.image).take(1);
    blocks = [...images, ..._paragraphsFromPlainText(ldBody)];
  }

  if (_endsWithSubscriptionPitch(blocks)) {
    // Só veio a prévia de uma matéria paga: trata como paywall.
    return ArticleContent(
      status: ContentStatus.paywall,
      finalUrl: finalUrl,
      leadImage: meta.image,
      reason: 'Matéria exclusiva para assinantes.',
    );
  }

  if (_textLength(blocks) < _minTextLength) {
    if (_paywallMarkers.hasMatch(html)) {
      return ArticleContent(
        status: ContentStatus.paywall,
        finalUrl: finalUrl,
        leadImage: meta.image,
        reason: 'Matéria exclusiva para assinantes.',
      );
    }
    return ArticleContent.failed(
      hasVideo
          ? 'Esta matéria parece ser um vídeo, sem texto para leitura. Abra no site para assistir.'
          : 'Não foi possível extrair o texto desta página.',
      finalUrl: finalUrl,
      alternateUrl: meta.alternate,
    );
  }

  // A og:image costuma ter resolução maior; a 1ª imagem do corpo, se for a
  // mesma, sai do texto para não aparecer duas vezes.
  var lead = meta.image;
  if (blocks.isNotEmpty && blocks.first.type == BlockType.image) {
    final first = blocks.first.src!;
    if (lead == null || _sameImage(lead, first)) {
      lead ??= first;
      blocks = blocks.sublist(1);
    }
  }
  return ArticleContent(status: ContentStatus.ok, finalUrl: finalUrl, blocks: blocks, leadImage: lead);
}

List<ContentBlock> _blocksFrom(List<Element> selected, Uri url) {
  final emitter = _Emitter(url);
  for (final e in selected) {
    emitter.element(e);
  }
  return _postProcess(emitter.blocks);
}

// ---------------------------------------------------------------- metadados

const _articleTypes = {
  'NewsArticle', 'Article', 'ReportageNews', 'AnalysisNewsArticle', 'BlogPosting', 'LiveBlogPosting',
  'OpinionNewsArticle', 'BackgroundNewsArticle', 'ReviewNewsArticle', 'Report',
};

// /video/, /videos/ ou o sufixo "_v1234" (RTP) indicam página de vídeo.
final _videoPath = RegExp(r'(^|/)videos?(/|$)|_v\d+/?$', caseSensitive: false);

class _Meta {
  String? image;
  String? alternate;
  String? articleBody;
  bool paywalled = false;
  bool video = false;

  static _Meta read(Document doc, Uri base) {
    final m = _Meta();
    String? metaContent(String selector) => doc.querySelector(selector)?.attributes['content'];
    m.image = resolveUrl(
      metaContent('meta[property="og:image"]') ??
          metaContent('meta[name="og:image"]') ??
          metaContent('meta[name="twitter:image"]') ??
          metaContent('meta[property="twitter:image"]'),
      base,
    );
    m.video = doc.querySelector('meta[property="og:video"], meta[property="og:video:url"]') != null ||
        (metaContent('meta[property="og:type"]')?.startsWith('video') ?? false);
    final amp = resolveUrl(doc.querySelector('link[rel="amphtml"]')?.attributes['href'], base);
    if (amp != null && amp != base.toString()) m.alternate = amp;
    for (final script in doc.querySelectorAll('script[type="application/ld+json"]')) {
      try {
        m._collect(jsonDecode(script.text), base);
      } on FormatException {
        // JSON-LD malformado: ignora.
      }
    }
    return m;
  }

  void _collect(Object? node, Uri base) {
    if (node is List) {
      for (final n in node) {
        _collect(n, base);
      }
      return;
    }
    if (node is! Map) return;
    final graph = node['@graph'];
    if (graph != null) _collect(graph, base);
    final type = node['@type'];
    final types = type is List ? type : [type];
    if (types.contains('VideoObject')) video = true;
    if (!types.any((t) => t is String && _articleTypes.contains(t))) return;

    if (_isFalse(node['isAccessibleForFree'])) paywalled = true;
    final parts = node['hasPart'];
    for (final part in parts is List ? parts : [parts]) {
      if (part is Map && _isFalse(part['isAccessibleForFree'])) paywalled = true;
    }
    final body = node['articleBody'];
    if (body is String && body.length > (articleBody?.length ?? 0)) articleBody = body;
    image ??= _imageFrom(node['image'], base);
  }

  static bool _isFalse(Object? v) => v == false || (v is String && v.toLowerCase() == 'false');

  static String? _imageFrom(Object? v, Uri base) {
    if (v is String) return resolveUrl(v, base);
    if (v is List && v.isNotEmpty) return _imageFrom(v.first, base);
    if (v is Map) return _imageFrom(v['url'] ?? v['contentUrl'], base);
    return null;
  }
}

final _paywallMarkers = RegExp(
  r'class="[^"]*\b(paywall|subscriber-only|premium-content|regwall|piano-offer|meteredContent)\b'
  r'|assine para (continuar|ler)|exclusiv[oa] para assinantes|já é assinante'
  r'|subscribe to (continue|read)|already a subscriber|subscribers only'
  r'|exclusivo para suscriptores|réservé aux abonnés|nur für abonnenten|riservato agli abbonati'
  r'|この記事は有料記事|有料会員限定|残り\d+文字',
  caseSensitive: false,
);

// Convite de assinatura no fim do texto extraído: a página só mostra a
// prévia de uma matéria paga.
final _subscriptionPitch = RegExp(
  r'assine para (continuar|ler)|exclusiv[oa] para assinantes|subscribe to (continue|read)|subscribers only'
  r'|exclusivo para suscriptores|réservé aux abonnés|nur für abonnenten|riservato agli abbonati'
  r'|この記事は有料記事|有料会員|読み放題|残り\d+文字',
  caseSensitive: false,
);

bool _endsWithSubscriptionPitch(List<ContentBlock> blocks) {
  final texts = blocks.where((b) => b.isText).toList();
  return texts.reversed.take(3).any((b) => _subscriptionPitch.hasMatch(b.text!));
}

// ---------------------------------------------------------------- limpeza

const _removeTags = {
  'script', 'style', 'noscript', 'iframe', 'form', 'button', 'input', 'select', 'textarea', 'nav',
  'footer', 'aside', 'svg', 'canvas', 'video', 'audio', 'object', 'embed', 'template', 'dialog', 'link', 'meta',
};

final _unlikely = RegExp(
  r'-ad-|ad-break|agegate|banner|breadcrumb|combx|comment|community|consent|cookie|cover-wrap|disqus|extra|footer|gdpr'
  r'|header|legends|menu|modal|most-?read|newsletter|outbrain|pager|pagination|popup|promo|recommend|related|remark'
  r'|replies|rss|share|shoutbox|sidebar|signup|skyscraper|social|sponsor|subscribe|supplemental|taboola|toolbar|trending',
  caseSensitive: false,
);
final _maybeCandidate = RegExp(r'and|article|body|column|content|main|shadow|story|materia|noticia', caseSensitive: false);
final _positive = RegExp(
  r'article|body|content|entry|hentry|h-entry|main|page|post|text|blog|story|materia|noticia|corpo|texto|conteudo',
  caseSensitive: false,
);
final _negative = RegExp(
  r'-ad-|hidden|banner|combx|comment|com-|contact|footer|gdpr|masthead|meta|outbrain|promo|related|scroll|share'
  r'|shoutbox|sidebar|skyscraper|sponsor|shopping|tags|widget',
  caseSensitive: false,
);
const _removeRoles = {'navigation', 'complementary', 'banner', 'contentinfo', 'dialog', 'search', 'menu'};

void _prune(Element e) {
  for (final child in e.children.toList()) {
    if (_shouldRemove(child)) {
      child.remove();
    } else {
      _prune(child);
    }
  }
}

bool _shouldRemove(Element e) {
  final tag = e.localName ?? '';
  if (_removeTags.contains(tag)) return true;
  if (e.attributes.containsKey('hidden')) return true;
  final style = e.attributes['style'];
  if (style != null && RegExp(r'display\s*:\s*none|visibility\s*:\s*hidden').hasMatch(style)) return true;
  if (_removeRoles.contains(e.attributes['role'])) return true;
  if (tag == 'body' || tag == 'article' || tag == 'main' || tag == 'a') return false;
  final match = '${e.className} ${e.id}';
  if (match.trim().isEmpty) return false;
  if (!_unlikely.hasMatch(match) || _maybeCandidate.hasMatch(match)) return false;
  // Classes como "ContainerWithSidebar" às vezes envolvem a matéria inteira.
  return e.querySelector('article, main, [itemprop="articleBody"]') == null;
}

// ---------------------------------------------------------------- pontuação

const _blockTags = {
  'p', 'div', 'section', 'article', 'ul', 'ol', 'table', 'blockquote', 'pre', 'figure',
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'header', 'main',
};

String _normalized(Element e) => normalizeSpaces(e.text);

double _linkDensity(Element e) {
  final length = _normalized(e).length;
  if (length == 0) return 0;
  var links = 0;
  for (final a in e.querySelectorAll('a')) {
    links += _normalized(a).length;
  }
  return links / length;
}

double _classWeight(Element e) {
  var w = 0.0;
  for (final v in [e.className, e.id]) {
    if (v.isEmpty) continue;
    if (_negative.hasMatch(v)) w -= 25;
    if (_positive.hasMatch(v)) w += 25;
  }
  return w;
}

double _initialScore(Element e, {required bool weightClasses}) {
  final base = switch (e.localName) {
    'div' || 'article' || 'main' || 'section' => 5.0,
    'pre' || 'td' || 'blockquote' => 3.0,
    'address' || 'ol' || 'ul' || 'dl' || 'dd' || 'dt' || 'li' || 'form' => -3.0,
    'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6' || 'th' => -5.0,
    _ => 0.0,
  };
  final itemprop = e.attributes['itemprop'] ?? '';
  return base + (weightClasses ? _classWeight(e) : 0) + (itemprop.contains('articleBody') ? 50 : 0);
}

List<Element> _selectContent(Element body, {bool weightClasses = true}) {
  final scores = <Element, double>{};
  final paragraphs = <Element>[
    ...body.querySelectorAll('p, pre, td'),
    ...body.querySelectorAll('div').where((d) => !d.children.any((c) => _blockTags.contains(c.localName))),
  ];
  for (final p in paragraphs) {
    final text = _normalized(p);
    if (text.length < 25) continue;
    final score = 1 + ','.allMatches(text).length + math.min(text.length / 100, 3);
    var ancestor = p.parent;
    var level = 0;
    while (ancestor != null && level < 3 && ancestor.localName != 'html') {
      final a = ancestor;
      scores.putIfAbsent(a, () => _initialScore(a, weightClasses: weightClasses));
      final divider = level == 0 ? 1 : (level == 1 ? 2 : level * 3);
      scores[a] = scores[a]! + score / divider;
      ancestor = a.parent;
      level++;
    }
  }
  if (scores.isEmpty) return [body];

  Element? top;
  var best = double.negativeInfinity;
  for (final entry in scores.entries) {
    final s = entry.value * (1 - _linkDensity(entry.key));
    scores[entry.key] = s;
    if (s > best) {
      best = s;
      top = entry.key;
    }
  }
  final parent = top!.parent;
  if (parent == null || top.localName == 'body') return [top];

  final threshold = math.max(10.0, best * 0.2);
  final selected = <Element>[];
  for (final sibling in parent.children) {
    if (identical(sibling, top)) {
      selected.add(sibling);
      continue;
    }
    var bonus = 0.0;
    if (top.className.isNotEmpty && sibling.className == top.className) bonus = best * 0.2;
    final s = scores[sibling];
    if (s != null && s + bonus >= threshold) {
      selected.add(sibling);
    } else if (sibling.localName == 'p') {
      final text = _normalized(sibling);
      final density = _linkDensity(sibling);
      if ((text.length > 80 && density < 0.25) ||
          (text.isNotEmpty && text.length <= 80 && density == 0 && RegExp(r'\.( |$)').hasMatch(text))) {
        selected.add(sibling);
      }
    } else if (sibling.localName == 'figure' && sibling.querySelector('img') != null) {
      selected.add(sibling);
    }
  }
  return selected;
}

// ---------------------------------------------------------------- blocos

const _inlineTags = {
  'a', 'span', 'strong', 'b', 'em', 'i', 'u', 'small', 'mark', 'sub', 'sup', 'time', 'abbr', 'cite', 'code', 'q',
  's', 'font', 'label', 'br', 'wbr', 'bdi', 'bdo', 'ins', 'del', 'var', 'kbd', 'data',
};

final _boilerplate = RegExp(
  r'^(leia (também|mais)|veja (também|mais)|saiba mais|read more|see also|related:|advertisement|publicidade|anúncio'
  r'|publicité|anuncio|werbung|pubblicità|continua (después|depois)|siga .{0,40} n[oa]s?|follow us|compartilhe|share this'
  r'|clique aqui|click here|assine|subscribe|newsletter|foto:|photo:|imagem:|фото:|getty images|reuters$|ap photo)',
  caseSensitive: false,
);

final _relatedBox = RegExp(
  r'related|relacionad|leia-?tamb|leiatamb|veja-?tamb|saiba-?mais|read-?more|more-?stories|recommended',
  caseSensitive: false,
);

final _badImage = RegExp(
  r'logo|icon|avatar|sprite|pixel|spacer|blank\.|placeholder|1x1|badge|emoji|gravatar|\.svg(\?|$)|data:image',
  caseSensitive: false,
);

class _Emitter {
  _Emitter(this.base);
  final Uri base;
  final blocks = <ContentBlock>[];
  final _seenImages = <String>{};

  void element(Element e) {
    switch (e.localName) {
      case 'h1' || 'script' || 'style' || 'table':
        return;
      case 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        if (_linkDensity(e) < 0.5) _heading(_normalized(e));
      case 'p':
        _imagesIn(e);
        final split = _boldLead(e);
        if (split == null) {
          _paragraph(_normalized(e), e);
        } else {
          _heading(split.title);
          _paragraph(split.body, split.body.isEmpty ? null : e);
        }
      case 'pre':
        _imagesIn(e);
        _paragraph(_normalized(e), e);
      case 'img':
        _image(e);
      case 'picture':
        _picture(e, caption: null);
      case 'figure':
        _figure(e);
      case 'blockquote':
        _imagesIn(e);
        final text = _normalized(e);
        if (text.length > 20 && _linkDensity(e) < 0.5) blocks.add(ContentBlock.quote(text));
      case 'ul' || 'ol':
        for (final li in e.children.where((c) => c.localName == 'li')) {
          _imagesIn(li);
          final text = _normalized(li);
          if (text.length > 2 && _linkDensity(li) < 0.5) blocks.add(ContentBlock.listItem(text));
        }
      default:
        _container(e);
    }
  }

  void _container(Element e) {
    final buffer = StringBuffer();
    var linkChars = 0;
    void flush() {
      final raw = buffer.toString();
      final text = normalizeSpaces(raw);
      final density = raw.trim().isEmpty ? 0.0 : linkChars / raw.trim().length;
      buffer.clear();
      linkChars = 0;
      // Texto solto que é quase todo link: lista de "leia também", menu etc.
      if (text.length >= 40 && !(density > 0.6 && text.length < 600)) _paragraph(text, null);
    }

    for (final node in e.nodes) {
      if (node is Text) {
        buffer.write(node.text);
      } else if (node is Element) {
        final tag = node.localName;
        if (tag == 'br') {
          if (node.nextElementSibling?.localName == 'br') flush();
          buffer.write(' ');
        } else if (_inlineTags.contains(tag) && node.querySelector('img, picture, figure') == null) {
          buffer.write(node.text);
          linkChars += tag == 'a'
              ? node.text.length
              : node.querySelectorAll('a').fold<int>(0, (n, a) => n + a.text.length);
        } else {
          flush();
          // Caixa de "relacionadas"/"leia também" dentro do corpo da matéria.
          if (!_relatedBox.hasMatch('${node.className} ${node.id}')) element(node);
        }
      }
    }
    flush();
  }

  void _heading(String text) {
    // "Leia também" e afins abrem listas de links, não seções da matéria.
    if (text.isNotEmpty && text.length < 200 && !_boilerplate.hasMatch(text)) blocks.add(ContentBlock.heading(text));
  }

  /// Intertítulo em negrito dentro do parágrafo, comum em sites brasileiros:
  /// `<p><strong>Título</strong><br>texto…</p>` ou `<p><strong>Título</strong></p>`.
  ({String title, String body})? _boldLead(Element p) {
    final nodes = p.nodes.where((n) => n is! Text || n.text.trim().isNotEmpty).toList();
    if (nodes.isEmpty) return null;
    final first = nodes.first;
    if (first is! Element || (first.localName != 'strong' && first.localName != 'b')) return null;
    final title = _normalized(first);
    if (title.length < 3 || title.length > 100 || RegExp(r'[.!?,;]$').hasMatch(title)) return null;
    if (first.querySelector('a, img') != null) return null;
    if (nodes.length == 1) return (title: title, body: '');
    final second = nodes[1];
    if (second is! Element || second.localName != 'br') return null;
    final body = normalizeSpaces(nodes.skip(2).map((n) => n.text ?? '').join(' '));
    return body.length >= 40 ? (title: title, body: body) : null;
  }

  void _paragraph(String text, Element? source) {
    if (text.length < 2) return;
    if (source != null && text.length < 300 && _linkDensity(source) > 0.6) return;
    if (text.length < 140 && _boilerplate.hasMatch(text)) return;
    if (blocks.isNotEmpty && blocks.last.text == text) return;
    if (text.length > 1500) {
      for (final piece in chunkText(text, 800)) {
        blocks.add(ContentBlock.paragraph(piece));
      }
    } else {
      blocks.add(ContentBlock.paragraph(text));
    }
  }

  void _imagesIn(Element e) {
    for (final img in e.querySelectorAll('img')) {
      _image(img);
    }
  }

  void _figure(Element e) {
    final caption = e.querySelector('figcaption');
    final captionText = caption == null ? null : normalizeSpaces(caption.text);
    final picture = e.querySelector('picture');
    if (picture != null) {
      _picture(picture, caption: captionText);
      return;
    }
    final img = e.querySelector('img');
    if (img != null) _image(img, caption: captionText);
  }

  void _picture(Element e, {required String? caption}) {
    final img = e.querySelector('img');
    String? src;
    for (final source in e.querySelectorAll('source')) {
      src = _bestFromSrcset(source.attributes['srcset'] ?? source.attributes['data-srcset']);
      if (src != null) break;
    }
    if (src != null) {
      _add(src, img, caption);
    } else if (img != null) {
      _image(img, caption: caption);
    }
  }

  void _image(Element img, {String? caption}) {
    final candidates = [
      img.attributes['data-src'],
      img.attributes['data-lazy-src'],
      img.attributes['data-original'],
      img.attributes['data-url'],
      _bestFromSrcset(img.attributes['data-srcset'] ?? img.attributes['srcset']),
      img.attributes['src'],
    ];
    for (final c in candidates) {
      if (c != null && _add(c, img, caption)) return;
    }
  }

  bool _add(String candidate, Element? img, String? caption) {
    final src = resolveUrl(candidate, base);
    if (src == null || _badImage.hasMatch(src)) return false;
    if (img != null) {
      final w = int.tryParse(img.attributes['width'] ?? '');
      final h = int.tryParse(img.attributes['height'] ?? '');
      if ((w != null && w < 100) || (h != null && h < 80)) return false;
    }
    final key = _imageKey(src);
    if (!_seenImages.add(key)) return true;
    final cap = (caption != null && caption.isNotEmpty) ? caption : null;
    blocks.add(ContentBlock.image(src, caption: cap));
    return true;
  }

  String? _bestFromSrcset(String? srcset) {
    if (srcset == null || srcset.trim().isEmpty) return null;
    String? best;
    var bestSize = -1.0;
    for (final part in srcset.split(RegExp(r',\s+'))) {
      final pieces = part.trim().split(RegExp(r'\s+'));
      if (pieces.isEmpty || pieces.first.isEmpty) continue;
      var size = 1.0;
      if (pieces.length > 1) {
        size = double.tryParse(pieces[1].replaceAll(RegExp('[wx]'), '')) ?? 1;
      }
      if (size > bestSize) {
        bestSize = size;
        best = pieces.first;
      }
    }
    return best;
  }
}

String _imageKey(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return url;
  final segments = uri.pathSegments.where((s) => s.isNotEmpty);
  return segments.isEmpty ? url : segments.last.toLowerCase();
}

bool _sameImage(String a, String b) => _imageKey(a) == _imageKey(b);

int _textLength(List<ContentBlock> blocks) =>
    blocks.where((b) => b.isText).fold(0, (n, b) => n + (b.text?.length ?? 0));

List<ContentBlock> _postProcess(List<ContentBlock> blocks) {
  final out = <ContentBlock>[];
  for (final b in blocks) {
    if (b.isText && out.any((o) => o.isText && o.text == b.text && b.text!.length > 30)) continue;
    out.add(b);
  }
  // Remove intertítulos e imagens soltos no fim (geralmente "Mais lidas" etc.).
  while (out.isNotEmpty && (out.last.type == BlockType.heading)) {
    out.removeLast();
  }
  return out.length > 400 ? out.sublist(0, 400) : out;
}

List<ContentBlock> _paragraphsFromPlainText(String text) {
  final parts = text.split(RegExp(r'\n\s*\n|\r?\n')).map(normalizeSpaces).where((p) => p.isNotEmpty).toList();
  final source = parts.length > 1 ? parts : chunkText(text, 600);
  return [for (final p in source) ContentBlock.paragraph(p)];
}
