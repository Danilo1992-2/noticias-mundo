import 'dart:convert';

/// Decodifica o corpo de uma resposta HTTP respeitando o charset declarado
/// (cabeçalho, declaração XML ou meta HTML). Sem declaração, tenta UTF-8
/// estrito e cai para Windows-1252, comum em feeds brasileiros antigos.
String decodeBody(List<int> bytes, {String? contentType}) {
  final data = bytes;
  if (data.length >= 3 && data[0] == 0xEF && data[1] == 0xBB && data[2] == 0xBF) {
    return utf8.decode(data.sublist(3), allowMalformed: true);
  }
  final charset = _charsetFromContentType(contentType) ?? _sniffCharset(data);
  switch (charset) {
    case 'iso-8859-1':
    case 'latin1':
    case 'latin-1':
    case 'iso8859-1':
    case 'windows-1252':
    case 'cp1252':
      return decodeWindows1252(data);
    case null:
    case 'utf-8':
    case 'utf8':
    case 'us-ascii':
    case 'ascii':
      try {
        return utf8.decode(data);
      } on FormatException {
        return charset == null ? decodeWindows1252(data) : utf8.decode(data, allowMalformed: true);
      }
    default:
      return utf8.decode(data, allowMalformed: true);
  }
}

String? _charsetFromContentType(String? contentType) {
  if (contentType == null) return null;
  final m = RegExp(r'charset\s*=\s*"?([\w.:-]+)', caseSensitive: false).firstMatch(contentType);
  return m?[1]?.toLowerCase();
}

String? _sniffCharset(List<int> bytes) {
  final head = latin1.decode(bytes.length > 2048 ? bytes.sublist(0, 2048) : bytes);
  final xml = RegExp(r'''<\?xml[^>]*encoding\s*=\s*["']([\w.:-]+)["']''', caseSensitive: false).firstMatch(head);
  if (xml != null) return xml[1]!.toLowerCase();
  final meta = RegExp(r'''<meta[^>]+charset\s*=\s*["']?([\w.:-]+)''', caseSensitive: false).firstMatch(head);
  return meta?[1]?.toLowerCase();
}

/// Windows-1252 é um superconjunto prático de ISO-8859-1 (aspas curvas, travessão etc.).
String decodeWindows1252(List<int> bytes) {
  final buffer = StringBuffer();
  for (final b in bytes) {
    if (b >= 0x80 && b <= 0x9F) {
      buffer.writeCharCode(_cp1252[b - 0x80]);
    } else {
      buffer.writeCharCode(b);
    }
  }
  return buffer.toString();
}

const _cp1252 = <int>[
  0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, //
  0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8D, 0x017D, 0x8F, //
  0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, //
  0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178,
];
