/// Formata datas em pt-BR sem depender de `intl`.
String formatRelative(DateTime date, DateTime now) {
  final local = date.toLocal();
  final nowLocal = now.toLocal();
  final diff = nowLocal.difference(local);
  if (diff.isNegative || diff.inMinutes < 1) return 'agora';
  if (diff.inMinutes < 60) return 'há ${diff.inMinutes} min';
  if (diff.inHours < 24 && local.day == nowLocal.day) return 'há ${diff.inHours} h';
  final yesterday = DateTime(nowLocal.year, nowLocal.month, nowLocal.day - 1);
  if (local.year == yesterday.year && local.month == yesterday.month && local.day == yesterday.day) {
    return 'ontem, ${_hm(local)}';
  }
  if (diff.inHours < 24) return 'há ${diff.inHours} h';
  return formatDateTime(local);
}

String formatDateTime(DateTime date) {
  final d = date.toLocal();
  return '${_two(d.day)}/${_two(d.month)}/${d.year} ${_hm(d)}';
}

String _hm(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
String _two(int n) => n.toString().padLeft(2, '0');
