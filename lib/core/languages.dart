/// Código primário do idioma ("pt-BR" -> "pt").
String primaryLanguage(String code) => code.toLowerCase().split(RegExp('[-_]')).first;

bool isPortuguese(String code) => primaryLanguage(code) == 'pt';

const _names = {
  'pt': 'português',
  'en': 'inglês',
  'es': 'espanhol',
  'fr': 'francês',
  'de': 'alemão',
  'it': 'italiano',
  'nl': 'holandês',
  'sv': 'sueco',
  'ru': 'russo',
  'ja': 'japonês',
  'ko': 'coreano',
  'zh': 'chinês',
  'id': 'indonésio',
  'tr': 'turco',
  'ar': 'árabe',
  'ca': 'catalão',
  'pl': 'polonês',
  'he': 'hebraico',
  'hi': 'hindi',
};

String languageName(String code) => _names[primaryLanguage(code)] ?? code;
