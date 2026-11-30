// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4397 (part 2) -- scripts/function_snapshot.py: the query reads every public function (or the named ones) as pg_get_functiondef,
// overloads in the order of their identity arguments; a full write leaves one file per function and removes a file whose function is
// gone; a partial write (a lane's prediction) touches only the named files; a name that is no plain identifier is refused.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _script = 'scripts/function_snapshot.py';

/// The licence and the origin, on every file the writer leaves (test/lint/spdx_headers_test).
const _header =
    '-- SPDX-License-Identifier: AGPL-3.0-or-later\n-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).\n';

ProcessResult _run(List<String> args) => Process.runSync('python3', [_script, ...args]);

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('function_snapshot'));
  tearDown(() => tmp.deleteSync(recursive: true));

  File answer(Map<String, String> bodies) => File('${tmp.path}/answer.json')..writeAsStringSync(jsonEncode(bodies));

  test('the query reads the public functions as pg_get_functiondef, overloads in identity order, and can name a few', () {
    final all = _run(['sql']).stdout as String;
    expect(all, contains('pg_get_functiondef(p.oid)'));
    expect(all, contains("n.nspname = 'public'"));
    expect(all, contains('order by pg_get_function_identity_arguments(p.oid)'));
    expect(all, isNot(contains('p.proname in')));
    expect(_run(['sql', '--only', 'stock_apply_lines,who_can_access_me']).stdout, contains("p.proname in ('stock_apply_lines', 'who_can_access_me')"));
    expect(_run(['sql', '--only', "x'; drop table t; --"]).exitCode, isNot(0), reason: 'a name is a plain identifier or nothing runs');
  });

  test('a full write leaves one file per function and removes the one whose function is gone', () {
    final out = Directory('${tmp.path}/functions')..createSync();
    File('${out.path}/gone.sql').writeAsStringSync('old');
    final r = _run(['write', answer({'f': 'CREATE OR REPLACE FUNCTION public.f()\n', 'g': 'A\nB'}).path, out.path]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(File('${out.path}/f.sql').readAsStringSync(), '${_header}CREATE OR REPLACE FUNCTION public.f()\n');
    expect(File('${out.path}/g.sql').readAsStringSync(), '${_header}A\nB\n', reason: 'one trailing newline, always');
    expect(File('${out.path}/gone.sql').existsSync(), isFalse);
  });

  test('a partial write touches only the named files, and a name that is no identifier is refused', () {
    final out = Directory('${tmp.path}/functions')..createSync();
    File('${out.path}/kept.sql').writeAsStringSync('kept\n');
    expect(_run(['write', answer({'f': 'body'}).path, out.path, '--partial']).exitCode, 0);
    expect(File('${out.path}/kept.sql').existsSync(), isTrue);
    expect(File('${out.path}/f.sql').readAsStringSync(), '${_header}body\n');
    expect(_run(['write', answer({'../x': 'body'}).path, out.path, '--partial']).exitCode, isNot(0));
  });
}
