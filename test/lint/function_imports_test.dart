// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5874 -- the server fetches what an import of a function names on the day of the delivery, and knows no lock file. So the
// sources name one exact version, which is the one that runs. `deno.lock` holds it for each check and each test, with everything
// it brings along; of that, a delivery can take a newer version.
//
// A new library or version: change the import, then write the lock file anew, so that nothing old stays in it:
//   rm supabase/functions/deno.lock
//   deno cache --lock=supabase/functions/deno.lock --frozen=false $(find supabase/functions -name '*.ts')
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

const _lock = 'supabase/functions/deno.lock';

/// A library from outside, up to the version: `npm:jose@5.9.6` of `npm:jose@5.9.6/jwt`.
final _outside = RegExp(
  r'''\b(?:from|import)\s*\(?\s*["'](?:((?:npm|jsr):(?:@[^/"']+/)?[^/"']+)|(https?://[^"']+))''',
);
final _exact = RegExp(r'@\d+\.\d+\.\d+$');

/// A command that loads the functions or their tests. The check of the catches loads nothing from outside.
final _loads = RegExp(
  r'\bdeno (?:run|check|test)\b(?![^|;&\n]*catch_check\.ts)[^|;&\n]*',
);

void main() {
  final sources = filesWithExtension(
    'supabase/functions',
    '.ts',
    recursive: true,
  );
  final imports = {
    for (final file in sources)
      file.path.replaceAll(r'\', '/'): [
        for (final m in _outside.allMatches(file.readAsStringSync()))
          (m[1] ?? m[2])!,
      ],
  };

  test('what is delivered names one exact version of each library', () {
    expect(imports.values.expand((of) => of), isNotEmpty);
    expect([
      for (final MapEntry(key: path, value: of) in imports.entries)
        if (!path.endsWith('_test.ts'))
          for (final library in of)
            if (!_exact.hasMatch(library)) '$path: $library',
    ], isEmpty);
  });

  test('the lock file holds what the functions and their tests name, and nothing else', () {
    final lock =
        jsonDecode(File(_lock).readAsStringSync()) as Map<String, Object?>;
    final brought = [
      for (final about in (lock['jsr']! as Map<String, Object?>).values)
        ...(about! as Map<String, Object?>)['dependencies'] as List<Object?>? ??
            const [],
    ];
    expect([
      for (final library in (lock['specifiers']! as Map<String, Object?>).keys)
        if (!brought.contains(library.replaceFirst(RegExp(r'@[^@/]+$'), '')))
          library,
    ], unorderedEquals(imports.values.expand((of) => of).toSet()));
  });

  test('every command that loads the functions holds to the lock file', () {
    var seen = 0;
    final without = <String>[];
    for (final file in [
      ...filesWithExtension('.github', '.yml', recursive: true),
      ...filesWithExtension('scripts', '.sh', recursive: true),
      ...filesWithExtension('tool', '.sh', recursive: true),
    ]) {
      // a command over several lines is read as one
      final text = file
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('#'))
          .join('\n')
          .replaceAll('\\\n', ' ');
      for (final m in _loads.allMatches(text)) {
        final command = m[0]!;
        if (!command.contains(RegExp(r'supabase/functions|\$'))) continue;
        seen++;
        if (!command.contains('--lock=$_lock --frozen')) {
          without.add('${file.path}: $command');
        }
      }
    }
    expect(seen, greaterThanOrEqualTo(9));
    expect(without, isEmpty);
  });
}
