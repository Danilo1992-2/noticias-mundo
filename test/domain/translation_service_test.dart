import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/domain/models/article_content.dart';
import 'package:mundonews/domain/services/translation_service.dart';

import '../fakes.dart';

void main() {
  late FakeTranslator translator;
  late FakeTranslationStore store;
  late FakeArticleRepository repo;
  late FakeClock clock;
  late TranslationService service;

  setUp(() {
    translator = FakeTranslator();
    store = FakeTranslationStore();
    repo = FakeArticleRepository();
    clock = FakeClock(DateTime(2026, 12, 10, 12));
    service = TranslationService(translator, store, clock: clock);
  });

  test('não traduz português e traduz os demais, salvando no cache', () async {
    final pt = repo.add(titulo: 'Já em português', idioma: 'pt');
    final en = repo.add(titulo: 'Hello', idioma: 'en');
    final translated = <int, String>{};
    await service.translateTitles(repo.articles, isCancelled: () => false, onTranslated: (id, t) => translated[id] = t);
    expect(translated, {en.id: '[pt] Hello'});
    expect(store.data['${en.id}/titulo'], '[pt] Hello');
    expect(store.data.containsKey('${pt.id}/titulo'), isFalse);
    expect(translator.calls, ['Hello']);
  });

  test('baixa cada modelo uma vez e avisa início e fim', () async {
    repo
      ..add(titulo: 'One', idioma: 'en')
      ..add(titulo: 'Dos', idioma: 'es')
      ..add(titulo: 'Two', idioma: 'en');
    final events = <String>[];
    final sub = service.modelEvents.listen((e) => events.add('${e.language}:${e.type.name}'));
    await service.translateTitles(repo.articles, isCancelled: () => false, onTranslated: (_, _) {});
    await pumpEventQueue();
    expect(translator.prepared, ['en', 'es']);
    expect(events, ['en:downloading', 'en:ready', 'es:downloading', 'es:ready']);
    await sub.cancel();
  });

  test('idiomas com modelo pronto são traduzidos antes de baixar outros', () async {
    translator.ready.add('es');
    translator.prepareGate = Completer<void>();
    repo
      ..add(titulo: 'English first in list', idioma: 'en')
      ..add(titulo: 'Español', idioma: 'es');
    final order = <String>[];
    final done = service.translateTitles(repo.articles, isCancelled: () => false, onTranslated: (_, t) => order.add(t));
    await pumpEventQueue();
    expect(order, ['[pt] Español']);
    translator.prepareGate!.complete();
    await done;
    expect(order, ['[pt] Español', '[pt] English first in list']);
  });

  test('sem rede: falha no modelo não trava e só tenta de novo após o intervalo', () async {
    translator.failPrepare = true;
    repo.add(titulo: 'Hello', idioma: 'en');
    await service.translateTitles(repo.articles, isCancelled: () => false, onTranslated: (_, _) {});
    expect(await service.ensureReady('en'), isFalse);
    expect(translator.prepared, ['en']);
    clock.current = clock.current.add(const Duration(minutes: 3));
    translator.failPrepare = false;
    expect(await service.ensureReady('en'), isTrue);
    expect(translator.prepared, ['en', 'en']);
  });

  test('cancelamento interrompe a tradução dos títulos', () async {
    for (var i = 0; i < 10; i++) {
      repo.add(titulo: 'T$i', idioma: 'en');
    }
    var count = 0;
    await service.translateTitles(repo.articles, isCancelled: () => count >= 3, onTranslated: (_, _) => count++);
    expect(count, 3);
  });

  test('blocos: traduz só texto, informa progresso e reaproveita o cache', () async {
    const blocks = [
      ContentBlock.paragraph('First'),
      ContentBlock.image('https://img/1.jpg'),
      ContentBlock.image('https://img/2.jpg', caption: 'Caption'),
      ContentBlock.heading('Title'),
    ];
    final progress = <int>[];
    final result = await service.translateBlocks(7, blocks, 'en', onProgress: (_, done, total) => progress.add(done * 10 + total));
    expect(result, ['[pt] First', null, '[pt] Caption', '[pt] Title']);
    expect(progress, [13, 23, 33]);
    translator.calls.clear();
    expect(await service.translateBlocks(7, blocks, 'en'), result);
    expect(translator.calls, isEmpty);
  });

  test('texto longo é traduzido em pedaços', () async {
    final long = List.generate(80, (i) => 'Sentence number $i is here.').join(' ');
    final out = await service.translateField(1, 'resumo', long, 'en');
    expect(translator.calls.length, greaterThan(1));
    expect(translator.calls.every((c) => c.length <= 1000), isTrue);
    expect(out, isNotNull);
  });
}
