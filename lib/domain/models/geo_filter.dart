import 'dart:convert';

/// Níveis da classificação geográfica das fontes, do mais amplo ao mais local.
enum GeoLevel {
  continente('Continente', 'continente'),
  pais('País', 'pais'),
  regiao('Região', 'regiao'),
  estado('Estado', 'estado'),
  cidade('Cidade', 'cidade');

  const GeoLevel(this.label, this.column);
  final String label;
  final String column;
}

/// Seleção em cascata: continente > país > região > estado > cidade.
/// Níveis podem ficar vazios (ex.: país sem região cadastrada).
class GeoFilter {
  const GeoFilter([Map<GeoLevel, String> values = const {}]) : _values = values;

  static const world = GeoFilter();

  final Map<GeoLevel, String> _values;

  bool get isWorld => _values.isEmpty;

  String? valueOf(GeoLevel level) => _values[level];

  Map<GeoLevel, String> get values => Map.unmodifiable(_values);

  /// Define [value] no [level] e descarta os níveis abaixo dele.
  GeoFilter select(GeoLevel level, String? value) {
    final next = <GeoLevel, String>{};
    for (final l in GeoLevel.values) {
      if (l.index < level.index && _values[l] != null) next[l] = _values[l]!;
    }
    if (value != null) next[level] = value;
    return GeoFilter(next);
  }

  /// Rótulo como "Brasil › Nordeste › PE"; "Mundo" quando vazio.
  String get label {
    if (isWorld) return 'Mundo';
    final parts = <String>[];
    for (final l in GeoLevel.values) {
      final v = _values[l];
      if (v != null) parts.add(v);
    }
    // Mostra só os dois níveis mais específicos para caber na barra.
    return parts.length <= 2 ? parts.join(' › ') : parts.sublist(parts.length - 2).join(' › ');
  }

  String get fullLabel {
    if (isWorld) return 'Mundo';
    return [for (final l in GeoLevel.values) if (_values[l] != null) _values[l]!].join(' › ');
  }

  String toJson() => jsonEncode({for (final e in _values.entries) e.key.name: e.value});

  static GeoFilter fromJson(String? json) {
    if (json == null || json.isEmpty) return world;
    try {
      final map = jsonDecode(json) as Map<String, dynamic>;
      final values = <GeoLevel, String>{};
      for (final l in GeoLevel.values) {
        final v = map[l.name];
        if (v is String && v.isNotEmpty) values[l] = v;
      }
      return GeoFilter(values);
    } on FormatException {
      return world;
    }
  }

  /// Chave estável, usada para guardar a hora da última atualização por filtro.
  String get key => toJson();

  @override
  bool operator ==(Object other) =>
      other is GeoFilter &&
      GeoLevel.values.every((l) => other._values[l] == _values[l]);

  @override
  int get hashCode => Object.hashAll(GeoLevel.values.map((l) => _values[l]));
}
