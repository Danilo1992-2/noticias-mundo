# MundoNews

Leitor de notícias do mundo inteiro, traduzidas para o português do Brasil.
App Android em Flutter, para uso pessoal (não publicado na loja), sem
backend: tudo roda no celular.

- Lista de matérias com imagem, título traduzido, fonte, país e data (mais
  recentes primeiro), com "puxar para atualizar".
- Leitura completa em modo leitor: o app baixa a página, extrai texto e
  imagens e traduz. Botões "Ver original" e "Abrir no site".
- Links do Google News são resolvidos numa WebView invisível até o endereço
  final.
- Paywall ou falha na extração: mostra o resumo do feed (ou o título) e o
  link. O app **não** contorna paywall.
- Leitura em voz alta (TTS do Android, pt-BR): play/pausa/parar, trecho
  anterior/próximo, velocidade de 0,5× a 2×, destaque do trecho lido.
- Filtro em cascata (continente › país › região › estado › cidade), que
  lembra a última escolha e baixa só os feeds do local escolhido.
- Busca nos títulos (original e traduzido), favoritos e tela de fontes.
- Leitura offline das matérias já abertas, inclusive as imagens.
- Tema claro/escuro (Material 3).

## Instalar no celular via USB

### 1. Preparar o celular (uma vez)

1. **Configurações › Sobre o telefone**: toque 7 vezes em **Número da
   versão** (em alguns aparelhos fica em *Informações do software*). Isso
   ativa as *Opções do desenvolvedor*.
2. **Configurações › Sistema › Opções do desenvolvedor**: ative **Depuração
   USB**.
3. Ligue o cabo USB no computador. No celular, aceite **Permitir depuração
   USB** para este computador (marque "Sempre permitir").

Confira no computador:

```bash
adb devices          # deve listar o aparelho como "device"
flutter devices
```

### 2a. Instalar o APK pronto

O APK gerado fica em `build/app/outputs/flutter-apk/app-release.apk`
(cerca de 100 MB, serve em qualquer aparelho).

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Há também APKs menores, um por arquitetura, gerados com
`flutter build apk --release --split-per-abi`. Celulares dos últimos anos usam
o `app-arm64-v8a-release.apk` (cerca de 36 MB). Na dúvida, veja com
`adb shell getprop ro.product.cpu.abi`.

Sem cabo, também dá para copiar o APK para o celular e abri-lo pelo
gerenciador de arquivos. O Android vai pedir para permitir a instalação de
apps desconhecidos para esse gerenciador.

### 2b. Compilar e instalar direto

Requisitos: Flutter 3.50 (Dart 3.14) ou mais novo, Android SDK e JDK 17.

```bash
flutter pub get
flutter run --release              # compila, instala e abre no celular conectado
# ou
flutter build apk --release        # gera o APK
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Duas notas de build:

- `android/app/proguard-rules.pro` mantém as classes do ML Kit. Sem ele, o
  R8 do release remove construtores que o ML Kit acessa por reflexão e a
  tradução para de funcionar (`MissingPluginException`).
- O lint do Android no release (`lintVital`) fica desligado em
  `android/app/build.gradle.kts`, porque a versão atual quebra com JDK 17.
  O `flutter analyze` continua valendo para o código Dart.

O APK de release é assinado com a chave de debug do computador, o que basta
para uso pessoal. Para atualizar o app depois, use sempre o mesmo computador
(ou a mesma chave); com outra chave, o Android exige desinstalar antes.

### 3. Primeiro uso

- **Tradução**: na primeira matéria de cada idioma, o app baixa o modelo do
  Google ML Kit (cerca de 30 MB por idioma, uma vez só). Um aviso aparece no
  topo da lista enquanto baixa. Depois a tradução funciona offline.
- **Voz**: o leitor usa a voz pt-BR do sistema. Se o app avisar que a voz
  está indisponível, instale-a em **Configurações › Acessibilidade › Saída de
  texto para fala** (motor do Google › Instalar dados de voz › Português
  (Brasil)).
- Ao abrir, a lista mostra "Mundo" (veículos nacionais e internacionais).
  Toque no local, abaixo do nome do app, para escolher continente, país,
  região, estado ou cidade.

## Fontes

As fontes vêm de `assets/sources.json` e são importadas para o banco na
primeira execução (e de novo quando o arquivo muda, preservando o que foi
ativado ou desativado no app). São 204 fontes, 129 delas ativas. Na tela
**Fontes** (menu ⋮) dá para ativar ou desativar cada uma e ver o resultado da
última atualização.

### Resultado dos testes (2026-12-10)

**Feeds**: os 129 feeds ativos foram lidos com o mesmo cliente HTTP e o
mesmo parser do app (`tool/check_feeds.dart`). 127 responderam de primeira;
ac24horas e NBC Bay Area deram tempo esgotado e funcionaram ao repetir.

**Matérias**: foi extraída a matéria mais recente de cada veículo
(`tool/check_articles.dart`).

| Resultado | Veículos | Observação |
|---|---|---|
| Texto completo | 99 de 107 | |
| Paywall (mostra resumo + link) | El País, SCMP, La Tercera, Le Monde | pago só em parte das matérias |
| Sem texto na matéria do dia | RTP, Al Jazeera (vídeos), Yonhap (nota "urgente" sem corpo), ANSA (publieditorial) | as outras matérias desses veículos extraem normalmente |

### Feeds que falharam e substitutos

| Fonte original | Problema | Substituto |
|---|---|---|
| The Guardian World | feed HTTP 403 | Sky News World, depois The Independent World |
| Euronews | feed HTTP 406 | Euronews (feed alternativo) |
| Asia Times | feed HTTP 429 | CNA Asia (Singapura) |
| Mail & Guardian | feed HTTP 404 | Daily Maverick |
| Egypt Independent | feed HTTP 403 | Mada Masr |
| The Standard (Quênia) | feed HTTP 403 | Capital FM Kenya, depois Kenyans.co.ke |
| LeiaJá (Recife) | feed HTTP 403 | Google News - Recife reativado |
| g1 São Paulo, g1 Pernambuco, MercoPress | feed parado | URL corrigida |

### Matérias bloqueadas ou pagas: veículo trocado

Estes feeds funcionam, mas as páginas das matérias recusam o app (HTTP 403)
ou o próprio site declara as matérias como pagas. Ficaram desativados e
podem ser reativados na tela Fontes; nesse caso o app mostra título, resumo e
o botão "Abrir no site".

| Fonte | Motivo | Substituto |
|---|---|---|
| New York Times World | matérias HTTP 403 | CBS News World |
| France 24 | matérias HTTP 403 | franceinfo |
| Japan Times | matérias HTTP 403 | 時事通信 (Jiji) - mais lidas |
| Sky News World | matérias HTTP 403 | The Independent World |
| Capital FM Kenya | matérias HTTP 403 | Kenyans.co.ke |
| Boston.com | pago (`isAccessibleForFree=false`) | NBC Boston |
| The San Francisco Standard | pago | NBC Bay Area |
| El Periódico - Barcelona | pago | La Vanguardia - Barcelona |
| Sydney Morning Herald - NSW | pago | Google News - Sydney (sem veículo local gratuito) |
| The Age - Victoria | pago | Google News - Melbourne (sem veículo local gratuito) |

### Veículos locais no lugar do agregador

Em 58 cidades, o agregador do Google News foi trocado por um veículo local
com RSS que passou nos testes (ex.: Rio Branco → ac24horas, Salvador → A
Tarde, Brasília → Metrópoles, Buenos Aires → Clarín Ciudades, Paris → 20
Minutes, Berlim → rbb24, Delhi → Times of India). A lista completa está no
campo `obs` de cada fonte em `assets/sources.json`. O agregador continua em
22 cidades onde não se achou veículo local com RSS acessível: Porto Velho,
Palmas, Fortaleza, Recife, Rio de Janeiro, Córdoba, Santiago, Lima,
Monterrey, Lisboa, Porto, Tóquio, Osaka, Seul, Tel Aviv, Cairo, Nairóbi,
Joanesburgo, Cidade do Cabo, Sydney, Melbourne e Auckland.

### Ferramentas

```bash
dart run tool/check_feeds.dart            # testa os feeds ativos (--todas inclui os desativados)
dart run tool/check_articles.dart         # extrai a matéria mais recente de cada veículo
dart run tool/check_articles.dart BBC g1  # só os veículos cujo nome contém o termo
dart run tool/check_candidates.dart URL…  # testa feeds candidatos (feed + 4 matérias)
```

Os scripts usam o mesmo User-Agent do app e não tentam contornar bloqueios
nem paywalls.

## Arquitetura

MVP com views passivas: cada tela (`*_page.dart`) implementa uma interface de
view e só desenha o modelo que o presenter envia. Presenters, domínio e núcleo
são Dart puro, sem Flutter nem plugins; um teste (`test/architecture_test.dart`)
garante isso.

```
lib/
  core/            datas de feed, charset, texto, URLs, idiomas, pool de tarefas
  domain/          modelos, interfaces de repositório e portas (Translator, SpeechEngine…)
    services/      FeedRefresher, TranslationService, ArticleLoader
  data/
    db/            SQLite: schema versionado, migrações, importação do sources.json
    repositories/  implementações SQLite
    feeds/         parser RSS/RDF/Atom
    net/           cliente HTTP (timeout, limite de tamanho, charset)
    reader/        extrator estilo Readability, decodificação do Google News
  services/        ML Kit, flutter_tts, WebView, cache de imagens, url_launcher
  presentation/    presenters, contratos e telas (home, article, read_aloud,
                   filter, search, favorites, sources)
  di.dart          raiz de composição (injeção de dependências)
```

**Banco** (`sqflite`, schema versão 1, migrações em `lib/data/db/migrations.dart`):
`fontes`, `materias` (sem duplicados por URL canônica nem por título),
`conteudos` (texto extraído, para leitura offline), `traducoes`, `favoritos` e
`preferencias`. Matérias não favoritas com mais de 7 dias são apagadas.

**Atualização dos feeds**: em paralelo (6 por vez, timeout de 15 s cada).
Uma fonte que falha não trava as outras; o erro fica registrado na tela
Fontes.

### Trocar o tradutor ou a voz

Tradução e voz ficam atrás de interfaces em `lib/domain/ports.dart`:

- `Translator` (hoje `MlKitTranslator`, em `lib/services/mlkit_translator.dart`)
- `SpeechEngine` (hoje `FlutterTtsEngine`, em `lib/services/flutter_tts_engine.dart`)

Para usar uma API, crie outra classe que implemente a interface e troque a
instância em `lib/di.dart` (campos `translation` e `speech`). O cache de
traduções, a divisão de textos longos e a fila de leitura continuam iguais.

## Testes

```bash
flutter analyze
flutter test
```

São 113 testes: presenters (lista, matéria, leitor em voz, filtro, busca,
favoritos, fontes), serviços de domínio, banco (com `sqflite_common_ffi`),
parser de feeds, extrator, utilitários e arquitetura.

## Limitações conhecidas

- Paywall não é contornado: o app mostra o resumo do feed e o link.
- Sites que recusam o acesso do app (HTTP 403) também caem no resumo, sem
  tentativas alternativas.
- O TTS do Android não tem pausa real: pausar para a fala e o play recomeça
  do início do trecho atual.
- Matérias só ficam offline depois de abertas uma vez.
