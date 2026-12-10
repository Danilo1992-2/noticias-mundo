/// Migrações do esquema, por versão. Para mudar o banco, acrescente uma nova
/// versão aqui (nunca edite uma já publicada) e aumente [schemaVersion].
const int schemaVersion = 1;

const Map<int, List<String>> migrations = {
  1: [
    '''
    CREATE TABLE fontes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      nome TEXT NOT NULL,
      url TEXT NOT NULL UNIQUE,
      idioma TEXT NOT NULL,
      tipo TEXT NOT NULL CHECK (tipo IN ('veiculo', 'agregador')),
      alcance TEXT,
      continente TEXT,
      pais TEXT,
      regiao TEXT,
      estado TEXT,
      cidade TEXT,
      visto_na_busca INTEGER NOT NULL DEFAULT 0,
      ativo INTEGER NOT NULL DEFAULT 1,
      obs TEXT,
      ultimo_status TEXT NOT NULL DEFAULT 'unknown',
      ultimo_erro TEXT,
      atualizado_em INTEGER
    )''',
    'CREATE INDEX idx_fontes_geo ON fontes (continente, pais, regiao, estado, cidade)',
    '''
    CREATE TABLE materias (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      fonte_id INTEGER NOT NULL REFERENCES fontes (id) ON DELETE CASCADE,
      url TEXT NOT NULL,
      url_chave TEXT NOT NULL UNIQUE,
      titulo_chave TEXT NOT NULL UNIQUE,
      guid TEXT,
      titulo TEXT NOT NULL,
      resumo TEXT,
      imagem_url TEXT,
      veiculo_origem TEXT,
      idioma TEXT NOT NULL,
      busca TEXT NOT NULL,
      publicado_em INTEGER NOT NULL,
      coletado_em INTEGER NOT NULL
    )''',
    'CREATE INDEX idx_materias_data ON materias (publicado_em DESC)',
    'CREATE INDEX idx_materias_fonte ON materias (fonte_id, publicado_em DESC)',
    '''
    CREATE TABLE conteudos (
      materia_id INTEGER PRIMARY KEY REFERENCES materias (id) ON DELETE CASCADE,
      status TEXT NOT NULL,
      url_final TEXT,
      imagem_principal TEXT,
      blocos_json TEXT NOT NULL,
      motivo TEXT,
      extraido_em INTEGER NOT NULL
    )''',
    '''
    CREATE TABLE traducoes (
      materia_id INTEGER NOT NULL REFERENCES materias (id) ON DELETE CASCADE,
      campo TEXT NOT NULL,
      texto TEXT NOT NULL,
      criado_em INTEGER NOT NULL,
      PRIMARY KEY (materia_id, campo)
    )''',
    '''
    CREATE TABLE favoritos (
      materia_id INTEGER PRIMARY KEY REFERENCES materias (id) ON DELETE CASCADE,
      criado_em INTEGER NOT NULL
    )''',
    '''
    CREATE TABLE preferencias (
      chave TEXT PRIMARY KEY,
      valor TEXT
    )''',
  ],
};
