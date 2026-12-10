import 'dart:convert';

import '../../core/url_utils.dart';

/// Links de artigos do Google News (news.google.com/rss/articles/...).
abstract final class GoogleNewsLinks {
  static bool isGoogleNews(String url) {
    final u = Uri.tryParse(url);
    if (u == null || u.host != 'news.google.com') return false;
    return u.pathSegments.contains('articles') || u.pathSegments.contains('read');
  }

  /// Formato antigo: o id em base64 contém a URL final (protobuf). O formato
  /// novo não contém; aí retorna null e é preciso resolver na WebView.
  static String? decode(String url) {
    final u = Uri.tryParse(url);
    if (u == null) return null;
    final segments = u.pathSegments;
    final index = segments.indexWhere((s) => s == 'articles' || s == 'read');
    if (index < 0 || index + 1 >= segments.length) return null;
    try {
      final bytes = base64Url.decode(base64Url.normalize(segments[index + 1]));
      final text = latin1.decode(bytes);
      final start = text.indexOf(RegExp('https?://'));
      if (start < 1) return null;
      var end = start;
      // Comprimento varint do protobuf imediatamente antes da URL.
      final b1 = bytes[start - 1];
      final length = (start >= 2 && bytes[start - 2] >= 0x80)
          ? (bytes[start - 2] & 0x7F) | (b1 << 7)
          : b1;
      if (length > 10 && start + length <= bytes.length) {
        end = start + length;
      } else {
        while (end < bytes.length && bytes[end] > 0x20 && bytes[end] < 0x7F) {
          end++;
        }
      }
      final candidate = text.substring(start, end);
      final parsed = Uri.tryParse(candidate);
      if (parsed == null || parsed.host.isEmpty || isGoogleHost(parsed.host)) return null;
      return candidate;
    } on FormatException {
      return null;
    } on RangeError {
      return null;
    }
  }
}
