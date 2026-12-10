/// Interpreta datas de feeds RSS/Atom.
///
/// Aceita ISO 8601 e RFC 822, inclusive com nomes de mês/dia em pt, es, it,
/// fr e de (ex.: "gio, 10 dic 2026 08:05:46 +0100"), que vários feeds usam,
/// e o formato americano "Thu, Dec 10 2026 04:08:52 PM".
///
/// [defaultOffset] vale para datas sem fuso (o parser de feed usa o fuso da
/// data do próprio canal); sem ele, a hora é tratada como UTC.
DateTime? parseFeedDate(String? raw, {Duration? defaultOffset}) {
  if (raw == null) return null;
  final text = raw.trim();
  if (text.isEmpty) return null;

  final iso = _parseIso(text);
  if (iso != null) return iso;
  final normalized = text.replaceAll(RegExp(r'\s+'), ' ');
  return _parseRfc822(normalized, defaultOffset) ?? _parseUs(normalized, defaultOffset);
}

/// Fuso declarado explicitamente numa data de feed, ou null se não houver.
Duration? feedDateOffset(String? raw) {
  if (raw == null) return null;
  final text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(text)) {
    final z = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').firstMatch(text);
    return z == null ? null : _offsetFromZone(z[1]!);
  }
  final zone = (_rfc822.firstMatch(text) ?? _us.firstMatch(text))?.namedGroup('zone')?.trim() ?? '';
  if (zone.isEmpty) return null;
  final name = zone.split(' ').first.toUpperCase();
  if (!zone.startsWith(RegExp('[+-]')) && !_zones.containsKey(name)) return null;
  return _offsetFromZone(zone);
}

DateTime? _parseIso(String text) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(text)) return null;
  // "2026-12-10 12:00:00 +0100" -> "2026-12-10T12:00:00+0100"
  var t = text.replaceFirstMapped(RegExp(r'^(\d{4}-\d{2}-\d{2})[ T]'), (m) => '${m[1]}T');
  t = t.replaceAllMapped(RegExp(r'T(.*?)\s+([+-]\d{2}:?\d{2}|Z)$'), (m) => 'T${m[1]}${m[2]}');
  final d = DateTime.tryParse(t);
  return d?.toUtc();
}

final _rfc822 = RegExp(
  r'^(?:[^\d\s,]+,?\s+)?(\d{1,2})\s+([^\s\d.]+)\.?\s+(\d{2,4})(?:\s+|T)(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(?<zone>.*)$',
  unicode: true,
);

// "Thu, Dec 10 2026 04:08:52 PM" (mês antes do dia, relógio de 12 h).
final _us = RegExp(
  r'^(?:[^\d\s,]+,?\s+)?([^\s\d.,]+)\.?\s+(\d{1,2}),?\s+(\d{4}),?\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([AaPp][Mm])?\s*(?<zone>.*)$',
  unicode: true,
);

DateTime? _parseUs(String text, Duration? defaultOffset) {
  final m = _us.firstMatch(text);
  if (m == null) return null;
  final month = _monthFromName(m[1]!);
  if (month == null) return null;
  var hour = int.parse(m[4]!);
  final meridiem = m[7]?.toUpperCase();
  if (meridiem != null) {
    if (hour < 1 || hour > 12) return null;
    hour = (hour % 12) + (meridiem == 'PM' ? 12 : 0);
  }
  return _build(
    year: int.parse(m[3]!),
    month: month,
    day: int.parse(m[2]!),
    hour: hour,
    minute: int.parse(m[5]!),
    second: m[6] == null ? 0 : int.parse(m[6]!),
    zone: m.namedGroup('zone')!.trim(),
    defaultOffset: defaultOffset,
  );
}

DateTime? _build({
  required int year,
  required int month,
  required int day,
  required int hour,
  required int minute,
  required int second,
  required String zone,
  required Duration? defaultOffset,
}) {
  if (day < 1 || day > 31 || hour > 23 || minute > 59 || second > 60) return null;
  final offset = zone.isEmpty ? (defaultOffset ?? Duration.zero) : _offsetFromZone(zone);
  return DateTime.utc(year, month, day, hour, minute, second).subtract(offset);
}

DateTime? _parseRfc822(String text, Duration? defaultOffset) {
  final m = _rfc822.firstMatch(text);
  if (m == null) return null;
  final day = int.parse(m[1]!);
  final month = _monthFromName(m[2]!);
  if (month == null) return null;
  var year = int.parse(m[3]!);
  if (year < 100) year += 2000;
  return _build(
    year: year,
    month: month,
    day: day,
    hour: int.parse(m[4]!),
    minute: int.parse(m[5]!),
    second: m[6] == null ? 0 : int.parse(m[6]!),
    zone: m.namedGroup('zone')!.trim(),
    defaultOffset: defaultOffset,
  );
}

int? _monthFromName(String name) {
  final n = name.toLowerCase();
  if (n.startsWith('juil')) return 7;
  if (n.startsWith('juin')) return 6;
  if (n.length < 3) return null;
  return _months[n.substring(0, 3)];
}

const _months = <String, int>{
  'jan': 1, 'ene': 1, 'gen': 1,
  'feb': 2, 'fev': 2, 'fév': 2,
  'mar': 3, 'mär': 3, 'mrz': 3,
  'apr': 4, 'abr': 4, 'avr': 4,
  'may': 5, 'mai': 5, 'mag': 5,
  'jun': 6, 'giu': 6,
  'jul': 7, 'lug': 7,
  'aug': 8, 'ago': 8, 'aoû': 8, 'aou': 8,
  'sep': 9, 'set': 9,
  'oct': 10, 'out': 10, 'ott': 10, 'okt': 10,
  'nov': 11,
  'dec': 12, 'dez': 12, 'dic': 12, 'déc': 12,
};

const _zones = <String, int>{
  'GMT': 0, 'UTC': 0, 'UT': 0, 'Z': 0, 'WET': 0,
  'EST': -300, 'EDT': -240, 'CST': -360, 'CDT': -300,
  'MST': -420, 'MDT': -360, 'PST': -480, 'PDT': -420,
  'BST': 60, 'CET': 60, 'CEST': 120, 'MEZ': 60, 'MESZ': 120, 'EET': 120, 'EEST': 180,
  'MSK': 180, 'IST': 330, 'JST': 540, 'KST': 540, 'HKT': 480, 'SGT': 480, 'WIB': 420,
  'AEST': 600, 'AEDT': 660, 'NZST': 720, 'NZDT': 780,
  'BRT': -180, 'ART': -180, 'SAST': 120, 'EAT': 180, 'WAT': 60,
};

Duration _offsetFromZone(String zone) {
  if (zone.isEmpty) return Duration.zero;
  final numeric = RegExp(r'^([+-])(\d{2}):?(\d{2})').firstMatch(zone);
  if (numeric != null) {
    final sign = numeric[1] == '-' ? -1 : 1;
    final minutes = int.parse(numeric[2]!) * 60 + int.parse(numeric[3]!);
    return Duration(minutes: sign * minutes);
  }
  final name = zone.split(RegExp(r'\s')).first.toUpperCase();
  return Duration(minutes: _zones[name] ?? 0);
}
