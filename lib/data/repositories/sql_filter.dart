import '../../domain/models/geo_filter.dart';

/// Monta o WHERE das fontes ativas de um filtro (alias `f` para `fontes`).
/// "Mundo" = veículos de alcance nacional/internacional.
(String, List<Object?>) sourceFilterWhere(GeoFilter filter, {String alias = 'f'}) {
  final clauses = <String>['$alias.ativo = 1'];
  final args = <Object?>[];
  if (filter.isWorld) {
    clauses.add("$alias.alcance = 'nacional/internacional'");
  } else {
    for (final level in GeoLevel.values) {
      final value = filter.valueOf(level);
      if (value != null) {
        clauses.add('$alias.${level.column} = ?');
        args.add(value);
      }
    }
  }
  return (clauses.join(' AND '), args);
}
