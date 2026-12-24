// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The package stays independent of the app: nothing but Flutter and the task
// recording package, no sentence of its own, every source file licensed.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every source file below [folder].
Iterable<File> _sources(String folder) => Directory(folder)
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'));

void main() {
  test('the manifest names Flutter and the recording package, nothing else',
      () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final deps = pubspec
        .split('dev_dependencies:')
        .first
        .split('\ndependencies:')
        .last;
    final names = RegExp(
      r'^  (\w+):',
      multiLine: true,
    ).allMatches(deps).map((m) => m.group(1));
    expect(names, ['flutter', 'deskilo_task_recording']);
    expect(pubspec, contains('publish_to: none'));
  });

  test('no source imports the app or another package, nor does the example', () {
    final bad = <String>[];
    for (final f in _sources('lib').followedBy(_sources('example'))) {
      final text = f.readAsStringSync();
      if (!text.startsWith('// SPDX-License-Identifier:')) {
        bad.add('${f.path}: no SPDX line');
      }
      for (final m in RegExp(
        r'''^(?:import|export) ['"]([^'"]+)''',
        multiLine: true,
      ).allMatches(text)) {
        final uri = m.group(1)!;
        if (uri.contains(':') &&
            // Dart's own timer; files and the network stay out.
            uri != 'dart:async' &&
            !uri.startsWith('package:flutter/') &&
            !uri.startsWith('package:deskilo_task_recording/') &&
            // The example is a user of this package; lib names its own files.
            !(f.path.startsWith('example') &&
                uri.startsWith('package:deskilo_task_guide_ui/'))) {
          bad.add('${f.path}: $uri');
        }
      }
    }
    expect(bad, isEmpty);
  });

  test('no source of the package holds a sentence: the host says every word',
      () {
    final literal = RegExp(r"'([^'\n]*)'");
    final bad = <String>[];
    // Of the package alone: an app, and so the example, has words.
    for (final f in _sources('lib')) {
      for (final line in f.readAsLinesSync()) {
        final code = line.trimLeft();
        if (code.startsWith('//') ||
            code.startsWith('import ') ||
            code.startsWith('export ')) {
          continue;
        }
        for (final m in literal.allMatches(line)) {
          final said = m.group(1)!;
          if (RegExp(r'[A-Za-z]{2,} [A-Za-z]{2,}').hasMatch(said)) {
            bad.add('${f.path}: $said');
          }
        }
      }
    }
    expect(bad, isEmpty);
  });
}
