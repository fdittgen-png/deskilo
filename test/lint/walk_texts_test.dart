// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The nightly walk through the app in a browser finds a button or a field by the app's own text, which it names by its
// key in the ARB files: t('payBackAction'). It walks after the merge, so a text that was renamed or removed is met
// here instead, before it.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A key: any word the walk asks the texts for, and a quoted word with a capital inside, such as a feature in a list.
final _key = RegExp(r"\bt\(\s*'([A-Za-z0-9_]+)'|'([a-z]+[A-Z][A-Za-z0-9]*)'");

/// The files of the walk that name texts of the app; its own test plays an app with other texts.
Iterable<File> _walk() => Directory('tool/web/walk')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.mjs') && !f.path.endsWith('run_test.mjs'));

void main() {
  test('every text the browser walk looks for is a text of the app', () {
    final texts = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map<String, dynamic>;
    final asked = <String>{};
    final gone = <String>[];
    for (final file in _walk()) {
      for (final (i, line) in file.readAsLinesSync().indexed) {
        for (final match in _key.allMatches(line)) {
          final key = match[1] ?? match[2]!;
          asked.add(key);
          if (!texts.containsKey(key)) gone.add('${file.path}:${i + 1} $key');
        }
      }
    }
    expect(asked.length, greaterThan(200), reason: 'the walk names its texts by key');
    expect(gone, isEmpty, reason: 'the walk would look for these in vain: name the new text and take the steps the page now asks for');
  });
}
