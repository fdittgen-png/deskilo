// SPDX-License-Identifier: AGPL-3.0-or-later
//
// scripts/pgtap_run.sh gives each running pgTAP file a copy of the database to
// itself. Run here with stand-ins for psql and pg_prove that write down what
// they are asked, these pin: every file runs once, the copies are made while
// the database is closed and removed afterwards, a failed file or a copy that
// cannot be made is a red run, and PGTAP_JOBS=1 (the nightly) uses the database
// itself. Two pin what is said about a slow file and the list of the slowest.
// The last one pins the lock two running files are kept apart by.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'database_stand_ins.dart';

/// Runs the script on [jobs] copies; pg_prove answers [proveExit].
Future<StandInRun> _pgtap({
  String jobs = '4',
  int proveExit = 0,
  String refuse = '',
  String url = localUrl,
}) => runWithStandIns(
  ['scripts/pgtap_run.sh', url],
  refuse: refuse,
  programs: {'pg_prove': 'exit $proveExit'},
  environment: {'PGTAP_JOBS': jobs},
);

void main() {
  final all = {
    for (final f in Directory('supabase/tests/database').listSync())
      if (f.path.endsWith('.sql')) f.path,
  };

  /// The files a pg_prove call names.
  List<String> filesOf(String call) => [
    for (final word in call.split(' '))
      if (word.endsWith('.sql')) word,
  ];

  test('every file runs once, the largest first', () async {
    final run = await _pgtap();
    expect(run.exitCode, 0, reason: run.output);
    final prove = run.calls.singleWhere((c) => c.startsWith('pg_prove '));
    expect(
      prove,
      startsWith('pg_prove --psql-bin scripts/lib/psql_on_copy.sh -j 4 '),
    );
    final files = filesOf(prove);
    expect(files, hasLength(all.length));
    expect(files.toSet(), all);
    final sizes = [for (final f in files) File(f).lengthSync()];
    expect(sizes, [...sizes]..sort((a, b) => b.compareTo(a)));
  });

  test(
    'the database is closed while it is copied and open for the tests',
    () async {
      final run = await _pgtap();
      final prove = run.indexOf('pg_prove ');
      final closed = run.indexOf('allow_connections false');
      final open = run.indexOf('allow_connections true');
      expect(closed, greaterThanOrEqualTo(0));
      expect(open, inExclusiveRange(closed, prove));
      for (var k = 1; k <= 4; k++) {
        expect(
          run.indexOf('create database test_copy_$k template "postgres"'),
          inExclusiveRange(closed, open),
          reason: 'copy $k',
        );
        expect(
          run.lastIndexOf('drop database if exists test_copy_$k '),
          greaterThan(prove),
          reason: 'copy $k stays behind',
        );
      }
    },
  );

  test('a failed file is a red run, and the copies go all the same', () async {
    final run = await _pgtap(proveExit: 1);
    expect(run.exitCode, 1);
    expect(
      run.lastIndexOf('drop database if exists test_copy_4 '),
      greaterThan(run.indexOf('pg_prove ')),
    );
  });

  test(
    'a copy that cannot be made is a red run and leaves the database open',
    () async {
      final run = await _pgtap(refuse: 'create database test_copy_3');
      expect(run.exitCode, 1);
      expect(
        run.output,
        contains('the copies of the database could not be made'),
      );
      expect(run.indexOf('pg_prove '), -1);
      expect(
        run.lastIndexOf('allow_connections true'),
        greaterThan(run.lastIndexOf('allow_connections false')),
      );
    },
  );

  test('only the database of a local stack is ever closed', () async {
    final run = await _pgtap(
      url: 'postgresql://postgres:x@db.example.org:5432/postgres',
    );
    expect(run.exitCode, 1);
    expect(run.output, contains('only the database of a local stack'));
    expect(run.indexOf('allow_connections'), -1);
    expect(run.indexOf('pg_prove '), -1);
  });

  test('PGTAP_JOBS=1 runs the files in the database itself', () async {
    final run = await _pgtap(jobs: '1');
    expect(run.exitCode, 0, reason: run.output);
    final prove = run.calls.singleWhere((c) => c.startsWith('pg_prove '));
    expect(prove, startsWith('pg_prove -d $localUrl '));
    expect(filesOf(prove).toSet(), all);
    expect(run.indexOf('create database'), -1);
  });

  test('a slow file is named with its query, and stopped at the limit', () async {
    // The database answers with one file over the first limit; over the second
    // one it stands only when the test says so.
    Future<StandInRun> slow({required bool stopped}) => runWithStandIns(
      ['scripts/pgtap_run.sh', localUrl],
      programs: {
        'pg_prove': 'sleep 2',
        'psql': r'''
case "$*" in
  *'count(*) from pg_extension'*) echo 0 ;;
  *pg_get_userbyid*) echo postgres ;;
  *'secs => 180'*) echo '77|test_copy_2|slow.sql runs for 200 s; query: select 1' ;;
  *'secs => 900'*) [ -z "$OVER" ] || echo '77|test_copy_2|slow.sql runs for 901 s' ;;
  *pg_stat_user_tables*) echo '#     members: planner 0 rows, live 250' ;;
esac''',
      },
      environment: {
        'PGTAP_JOBS': '4',
        'PGTAP_LOOK': '0.3',
        'OVER': stopped ? 'yes' : '',
      },
    );
    final run = await slow(stopped: false);
    expect(run.exitCode, 0, reason: run.output);
    expect(
      '# slow: slow.sql runs for 200 s'.allMatches(run.output).length,
      greaterThan(1),
    );
    expect('planner 0 rows'.allMatches(run.output), hasLength(1));
    expect(run.indexOf('/test_copy_2 '), greaterThanOrEqualTo(0));
    expect(run.indexOf('pg_terminate_backend(77)'), -1);

    final ended = await slow(stopped: true);
    expect(
      ended.output,
      contains('a pgTAP file is stopped after 900 s: slow.sql runs for 901 s'),
    );
    expect(ended.indexOf('pg_terminate_backend(77)'), greaterThanOrEqualTo(0));
  });

  test(
    'the slowest files stand at the end, and a red file stays red',
    () async {
      final run = await runWithStandIns(
        ['scripts/pgtap_run.sh', localUrl],
        programs: {
          // It starts two of the files, as pg_prove does, and passes their exit on.
          'pg_prove': r'''
"$2" --file supabase/tests/database/a.sql && "$2" --file supabase/tests/database/b.sql''',
          'psql': r'''
case "$*" in
  *'count(*) from pg_extension'*) echo 0 ;;
  *pg_get_userbyid*) echo postgres ;;
  *a.sql*) echo "named $PGAPPNAME"; sleep 2 ;;
  *b.sql*) exit 3 ;;
esac''',
        },
        environment: {'PGTAP_JOBS': '4'},
      );
      expect(run.exitCode, 1);
      expect(run.output, contains('named pgtap:a.sql'));
      expect(
        run.output,
        matches(
          RegExp(
            r'# the ten slowest files:\n#   [23] s  a\.sql\n#   [01] s  b\.sql',
          ),
        ),
      );
    },
  );

  test('a file has its copy to itself until its program ends', () async {
    // Three files, two copies: the stand-in for psql fails when it finds
    // another one still working on the copy it was given.
    final locks = Directory.systemTemp.createTempSync('copies_');
    addTearDown(() => locks.deleteSync(recursive: true));
    final runs = await Future.wait([
      for (var i = 0; i < 3; i++)
        runWithStandIns(
          ['scripts/lib/psql_on_copy.sh', '--file', '$i.sql'],
          programs: {
            'psql': r'''for url in "$@"; do :; done; held="$COPIES_LOCKS/in-use-${url##*/}"
mkdir "$held" || exit 1; sleep .3; rmdir "$held"''',
          },
          environment: {
            'COPIES': '2',
            'COPIES_LOCKS': locks.path,
            'COPIES_URL': localUrl,
          },
        ),
    ]);
    expect(runs.map((r) => r.exitCode), everyElement(0));
    final copies = [for (final r in runs) r.calls.single.split(' ').last];
    expect(copies.toSet(), {
      for (final k in [1, 2])
        localUrl.replaceFirst('/postgres', '/test_copy_$k', 20),
    });
  });
}
