/// Chave canônica de uma URL para evitar matérias duplicadas: ignora esquema,
/// "www.", fragmento, barra final e parâmetros de rastreamento.
String urlKey(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || uri.host.isEmpty) return url.trim().toLowerCase();
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  final params = Map.of(uri.queryParameters)
    ..removeWhere((k, _) => _tracking.hasMatch(k));
  final sortedKeys = params.keys.toList()..sort();
  final query = sortedKeys.map((k) => '$k=${params[k]}').join('&');
  var path = uri.path;
  if (path.length > 1 && path.endsWith('/')) path = path.substring(0, path.length - 1);
  return '$host$path${query.isEmpty ? '' : '?$query'}';
}

final _tracking = RegExp(r'^(utm_\w+|oc|fbclid|gclid|cmpid|ito|xtor|at_\w+|ns_\w+|ref|rss|from|origin|s_cid)$');

String? resolveUrl(String? candidate, Uri base) {
  if (candidate == null) return null;
  final c = candidate.trim();
  if (c.isEmpty || c.startsWith('data:') || c.startsWith('javascript:')) return null;
  try {
    final resolved = base.resolve(c);
    if (resolved.scheme != 'http' && resolved.scheme != 'https') return null;
    return resolved.toString();
  } on FormatException {
    return null;
  }
}

bool isGoogleHost(String host) {
  final h = host.toLowerCase();
  return h == 'google.com' ||
      h.endsWith('.google.com') ||
      RegExp(r'(^|\.)google\.[a-z.]{2,6}$').hasMatch(h) ||
      h.endsWith('.gstatic.com') ||
      h.endsWith('.googleusercontent.com') ||
      h.endsWith('.googleapis.com');
}
