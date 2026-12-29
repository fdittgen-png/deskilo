// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The switch of scripts/business_move.py on the side of the tool: the release is shown only after the commit that lets the business
// go, a refusal shows none, a lost answer sends the operator back to the same step, and the operator's own file knows who left.
// A stand-in for psql answers. What the database decides is shown by 1506_a_business_lets_go.sql, two servers by
// scripts/business_move_switch_check.sh.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:flutter_test/flutter_test.dart';

const _release = 'aaaabbbbccccddddeeeeffff0000111122223333';
const _business = '00000000-0000-4000-8000-000000000001';
const _place = '00000000-0000-4000-8000-000000000002';
const _receipt = '{"format": 1, "business": "$_business", "place": "$_place"}';

/// Stands in for psql: writes each line it reads into the log, answers what the file answers.json holds for a function, and ends at a
/// commit when the file broken is there.
const _psql = r'''
#!/usr/bin/env python3
import json, os, pathlib, sys
here = pathlib.Path(__file__).parent
answers = json.loads((here / 'answers.json').read_text())
for line in sys.stdin:
    line = line.rstrip('\n')
    with open(here / 'log', 'a') as log:
        log.write(line + '\n')
    if line.startswith('\\echo '):
        print(line[7:-1].replace('\\\\', '\\'), flush=True)
    elif line == 'commit;' and (here / 'broken').exists():
        sys.exit(3)
    else:
        for name, said in answers.items():
            if name in line:
                print(said if isinstance(said, str) else json.dumps(said), flush=True)
''';

late Directory _dir;

/// Runs the tool with [arguments] over the stand-in; its exit and its words.
Future<(int, String)> _run(List<String> arguments, Map<String, Object> answers, {bool broken = false}) async {
  File('${_dir.path}/answers.json').writeAsStringSync(jsonEncode({'installation_id': 'server-a', ...answers}));
  if (broken) File('${_dir.path}/broken').createSync();
  final psql = File('${_dir.path}/psql')..writeAsStringSync(_psql.trimLeft());
  await Process.run('chmod', ['+x', psql.path]);
  final done = await Process.run(
    'python3',
    ['-B', 'scripts/business_move.py', ...arguments],
    environment: {
      'PATH': '${_dir.path}:${Platform.environment['PATH']}',
      'BUSINESS_MOVE_DATABASE_URL': 'postgresql://nobody@127.0.0.1/none',
      'BUSINESS_MOVE_PASS': 'the pass',
      'BUSINESS_MOVE_LEFT_FILE': '${_dir.path}/own/left.json',
    },
  );
  return (done.exitCode, '${done.stdout}${done.stderr}');
}

const _letGo = {
  'business_move_let_go': {'released_at': '2026-12-29T09:00:00+00:00', 'again': false},
  'business_move_release': {
    'release': _release, 'business': _business, 'name': 'House', 'address': 'https://new.example', 'released_at': '2026-12-29T09:00:00+00:00',
  },
};

void main() {
  setUp(() => _dir = Directory.systemTemp.createTempSync('business_switch_'));
  tearDown(() => _dir.deleteSync(recursive: true));

  test('the release is asked for after the commit, and the own file names the business without it', () async {
    final (code, said) = await _run(['release', _receipt], _letGo);
    expect(code, 0, reason: said);
    expect(said.trimRight().split('\n').last, _release);
    final log = File('${_dir.path}/log').readAsStringSync();
    final letGo = log.indexOf('business_move_let_go'), commit = log.indexOf('commit;');
    expect(letGo >= 0 && letGo < commit && commit < log.indexOf('business_move_release'), isTrue, reason: log);
    final own = File('${_dir.path}/own/left.json');
    expect(own.readAsStringSync(), allOf(contains(_place), contains('2026-12-29'), isNot(contains(_release))));
    expect(own.statSync().mode & 0x3f, 0, reason: 'only the operator reads it');
    await _run(['release', _receipt], _letGo);
    expect(jsonDecode(own.readAsStringSync()), hasLength(1), reason: 'asked again it is noted once');
  });

  test('a refusal is said with its code, committed and shows no release', () async {
    final (code, said) = await _run(['release', _receipt], {
      ..._letGo,
      'business_move_let_go': {'refused': DkCode.dkr27, 'reason': 'changed', 'said': 'something changed'},
    });
    expect(code, 1);
    expect(said, allOf(contains('something changed (${DkCode.dkr27}, changed)'), isNot(contains(_release))));
    expect(File('${_dir.path}/log').readAsStringSync(), contains('commit;'));
    expect(File('${_dir.path}/own/left.json').existsSync(), isFalse);
  });

  test('a commit whose answer is lost shows no release and names the way on', () async {
    final (code, said) = await _run(['release', _receipt], _letGo, broken: true);
    expect(code, 2);
    expect(said, allOf(contains('call the same step again'), isNot(contains(_release))));
  });

  test('what is no receipt reaches no database', () async {
    final (code, said) = await _run(['release', '["receipt"]'], _letGo);
    expect(code, 1);
    expect(said, contains('not a receipt'));
    expect(File('${_dir.path}/log').existsSync(), isFalse);
  });

  test('after a restore the own file finds the business the server does not know as left', () async {
    await _run(['release', _receipt], _letGo);
    var (code, said) = await _run(['left'], {'business_move_left': '[]'});
    expect(code, 0);
    expect(said, contains('1 business(es) left'));
    (code, said) = await _run(['left'], {'business_move_left': '["$_place"]'});
    expect(code, 1);
    expect(said, contains('put it to rest at once'));
  });
}
