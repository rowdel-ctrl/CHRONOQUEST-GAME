// Every text the code sends through T('...') or TF('...') needs an English entry, or it shows in
// Tagalog when the student chose English. This scans the code and lists any that are missing, so a
// new text cannot be forgotten.
import 'dart:io';

import 'package:chronoquest/core/app_language.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every T() and TF() text in lib has an English entry', () {
    final table = englishTableForTesting;
    // T('...') and TF('...') with a single- or double-quoted text.
    final single = RegExp(r"\bTF?\(\s*'((?:[^'\\\n]|\\.)*)'");
    final double = RegExp(r'\bTF?\(\s*"((?:[^"\\\n]|\\.)*)"');
    final missing = <String>{};
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') || file.path.endsWith('app_language.dart')) continue;
      final src = file.readAsStringSync();
      for (final re in [single, double]) {
        for (final m in re.allMatches(src)) {
          final key = m.group(1)!.replaceAll(r"\'", "'");
          if (!table.containsKey(key)) missing.add('${file.path.replaceAll('\\', '/')}: $key');
        }
      }
    }
    expect(missing, isEmpty, reason: 'texts with no English entry:\n${missing.join('\n')}');
  });

  test('no English entry is empty, and the {marks} match the Tagalog', () {
    final mark = RegExp(r'\{(\w+)\}');
    table.forEach((tl, en) {
      expect(en.trim(), isNotEmpty, reason: tl);
      final a = mark.allMatches(tl).map((m) => m.group(1)).toSet();
      final b = mark.allMatches(en).map((m) => m.group(1)).toSet();
      expect(b, a, reason: 'marks differ for "$tl"');
    });
  });
}

Map<String, String> get table => englishTableForTesting;
