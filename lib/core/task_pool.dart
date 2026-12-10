/// Executa [task] para cada item com no máximo [concurrency] tarefas
/// simultâneas. Erros de uma tarefa não interrompem as demais: cada uma deve
/// tratar suas próprias exceções (ou o resultado conterá o erro).
Future<List<R>> runPooled<T, R>(
  Iterable<T> items,
  int concurrency,
  Future<R> Function(T item) task,
) async {
  final list = items.toList();
  final results = List<R?>.filled(list.length, null);
  var next = 0;

  Future<void> worker() async {
    while (true) {
      final index = next++;
      if (index >= list.length) return;
      results[index] = await task(list[index]);
    }
  }

  final workers = List.generate(
    concurrency.clamp(1, list.isEmpty ? 1 : list.length),
    (_) => worker(),
  );
  await Future.wait(workers);
  return results.cast<R>();
}
