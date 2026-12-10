import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// MVP: presenters, domínio e núcleo são Dart puro (sem Flutter nem plugins).
void main() {
  final forbidden = RegExp(r'''import\s+['"]package:(flutter|material_ui|sqflite|google_mlkit|flutter_tts|webview_flutter|cached_network_image|url_launcher)''');

  Iterable<File> dartFiles(String dir) => Directory(dir)
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));

  test('presenters e contratos não importam Flutter', () {
    final files = dartFiles('lib/presentation').where((f) =>
        f.path.endsWith('_presenter.dart') || f.path.endsWith('_contract.dart') || f.path.contains('/common/'));
    expect(files, isNotEmpty);
    for (final f in files) {
      expect(forbidden.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
    }
  });

  test('domínio e core não importam Flutter nem plugins', () {
    for (final f in [...dartFiles('lib/domain'), ...dartFiles('lib/core')]) {
      expect(forbidden.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
    }
  });
}
