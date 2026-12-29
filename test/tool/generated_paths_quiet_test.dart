// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A search and a diff show written code. The generated files are named twice, for git in .gitattributes and for ripgrep in
// .ignore; this holds the two lists together, and keeps the files people write and review out of both.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The lines of a list file that name a path.
List<String> _entries(String path) => [
  for (final line in File(path).readAsLinesSync())
    if (line.trim().isNotEmpty && !line.startsWith('#')) line.trim(),
];

/// What git answers for the `diff` attribute of [path]: `unset` when its text is left out of a diff.
String _diffAttribute(String path) =>
    (Process.runSync('git', ['check-attr', 'diff', '--', path]).stdout as String).trim().split(': ').last;

/// Whether .ignore hides [path]. Git reads the file here because it has the same syntax and is always installed.
bool _hidden(String path) =>
    Process.runSync('git', ['-c', 'core.excludesFile=.ignore', 'check-ignore', '-q', '--no-index', path]).exitCode == 0;

void main() {
  test('every path whose diff is left out is hidden from a search, and the other way round', () {
    final quiet = [
      for (final line in _entries('.gitattributes'))
        if (line.split(RegExp(r'\s+')) case [final path, ...final attributes] when attributes.contains('-diff')) path,
    ];
    expect(quiet, isNotEmpty);
    expect(_entries('.ignore'), unorderedEquals(quiet));
  });

  test('a generated file is quiet in both', () {
    for (final path in ['assets/help/en.md', 'lib/l10n/app_en.arb', 'lib/l10n/app_localizations_de.dart']) {
      expect(_diffAttribute(path), 'unset', reason: path);
      expect(_hidden(path), isTrue, reason: path);
    }
  });

  test('what people write or review stays visible in both', () {
    for (final path in ['assets/instance/bundle.json', '.gitattributes']) {
      expect(_diffAttribute(path), 'unspecified', reason: path);
      expect(_hidden(path), isFalse, reason: path);
    }
    for (final folder in ['lib/l10n/_fragments', 'supabase/migrations', 'supabase/schema/functions']) {
      final path = Directory(folder).listSync(recursive: true).whereType<File>().first.path;
      expect(_diffAttribute(path), 'unspecified', reason: path);
      expect(_hidden(path), isFalse, reason: path);
    }
  });
}
