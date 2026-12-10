const _isoByCountry = {
  'Brasil': 'BR', 'Argentina': 'AR', 'Uruguai': 'UY', 'Chile': 'CL', 'Peru': 'PE',
  'Colômbia': 'CO', 'Estados Unidos': 'US', 'Canadá': 'CA', 'México': 'MX',
  'Reino Unido': 'GB', 'Alemanha': 'DE', 'França': 'FR', 'Espanha': 'ES', 'Itália': 'IT',
  'Portugal': 'PT', 'Países Baixos': 'NL', 'Suécia': 'SE', 'Polônia': 'PL', 'Rússia': 'RU',
  'Catar': 'QA', 'Hong Kong': 'HK', 'Japão': 'JP', 'Índia': 'IN', 'China': 'CN',
  'Coreia do Sul': 'KR', 'Indonésia': 'ID', 'Israel': 'IL', 'Turquia': 'TR', 'Singapura': 'SG',
  'África do Sul': 'ZA', 'República do Congo': 'CG', 'Egito': 'EG', 'Nigéria': 'NG',
  'Quênia': 'KE', 'Austrália': 'AU', 'Nova Zelândia': 'NZ',
};

/// Bandeira em emoji a partir do nome do país em português (vazio se desconhecido).
String flagOf(String? country) {
  final iso = _isoByCountry[country];
  if (iso == null) return '';
  return String.fromCharCodes(iso.codeUnits.map((c) => 0x1F1E6 + c - 0x41));
}
