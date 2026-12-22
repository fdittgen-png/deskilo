// SPDX-License-Identifier: AGPL-3.0-or-later
//
// scripts/pgtap_run.sh runs the pgTAP files in two batches: in parallel the
// files that hold nothing another file can wait on, serially after them the
// rest. These pin the split it reads from the tree: every file exactly once,
// a file with a lock or a shared fixture key in the serial batch, and one
// serial batch when PGTAP_JOBS is 1 (the nightly).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, String> _list({Map<String, String>? env}) {
  final r = Process.runSync(
    'bash',
    ['scripts/pgtap_run.sh', '--list'],
    environment: env,
  );
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return {
    for (final l in '${r.stdout}'.trim().split('\n'))
      l.substring(l.indexOf(' ') + 1): l.substring(0, l.indexOf(' ')),
  };
}

void main() {
  final files = [
    for (final f in Directory('supabase/tests/database').listSync())
      if (f.path.endsWith('.sql')) f.path,
  ]..sort();

  test('every file lands in exactly one batch', () {
    final split = _list();
    final lines = split.length;
    expect(lines, files.length);
    expect(split.keys.toSet(), files.toSet());
    expect(split.values.toSet(), {'parallel', 'serial'});
  });

  test('a file with DDL, a trigger toggle or a shared key runs serially', () {
    final split = _list();
    final lock = RegExp(
      r'\b(alter\s+table|create\s+trigger|disable\s+trigger|pg_sleep|advisory)',
      caseSensitive: false,
    );
    for (final f in files) {
      final body = File(f)
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('--'))
          .join('\n');
      if (lock.hasMatch(body)) expect(split[f], 'serial', reason: f);
    }
  });

  test('a file that compares sequence positions runs serially', () {
    // Another file beside it takes numbers from the same sequences, and a
    // rollback does not give them back.
    final split = _list();
    final reads = files.where(
      (f) => File(f).readAsStringSync().contains('pg_sequences'),
    );
    expect(reads, isNotEmpty);
    for (final f in reads) {
      expect(split[f], 'serial', reason: f);
    }
  });

  test('PGTAP_JOBS=1 runs every file serially', () {
    final split = _list(env: {'PGTAP_JOBS': '1'});
    expect(split.values.toSet(), {'serial'});
    expect(split.length, files.length);
  });
}
