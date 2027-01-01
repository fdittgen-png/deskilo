// SPDX-License-Identifier: AGPL-3.0-or-later
//
// scripts/backup.py without a database: a backup is whole or there is none, what is no backup is refused in words before the
// installation is touched, and the address is never said. Stand-ins answer for psql, pg_dump and docker. That a business comes back
// with the same commands is shown on real databases by scripts/restore_check.sh.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import 'database_stand_ins.dart';

const _password = 'pass-of-the-server';

/// Answers what the script asks; the rows a statement brings are read and noted, and $REFUSE names a statement that fails.
const _psql = r'''
exec python3 -u -c '
import json, os, sys
log = open(os.environ["LOG"], "a")
counted = 0
for line in sys.stdin:
    line = line.rstrip("\n")
    if line: print(line[:200], file=log, flush=True)
    refuse = os.environ.get("REFUSED")
    if refuse and refuse in line:
        print("ERROR:  23505: on " + os.environ.get("PGHOST", ""), file=sys.stderr); sys.exit(3)
    if line.startswith("copy ") and line.endswith("from stdin;"):
        while sys.stdin.readline() != "\\.\n": pass
    elif line.startswith("\\echo "): print(line[7:-1].replace("\\\\", "\\"), flush=True)
    elif "to_regclass" in line: print("t", flush=True)
    elif "pg_export_snapshot" in line: print("00000003-1", flush=True)
    elif line.startswith("select jsonb_build_object("): print(os.environ["FACTS"], flush=True)
    elif "md5(" in line: print(json.dumps({"public.push_config": "its own"}), flush=True)
    elif "jsonb_object_agg(t, n)" in line: print(os.environ["COUNTS"], flush=True)
'
''';

/// Its version is $PG_DUMP; it writes the file $DUMP. $BREAKS: it ends in the middle and names the server.
const _pgDump = r'''
if [ "$1" = --version ]; then echo "pg_dump (PostgreSQL) $PG_DUMP.4"; exit 0; fi
if [ -n "$SLOW" ]; then kill -TERM "$PPID"; exec sleep 20; fi
if [ -n "$BREAKS" ]; then head -c 900 "$DUMP"; echo "connection to $PGHOST lost" >&2; exit 1; fi
exec cat "$DUMP"''';

/// Runs what it is told as if inside, and notes how it was called.
const _docker = r'''while [ "$1" != pg_dump ]; do shift; done; shift; exec cat "$DUMP"''';

/// A machine with an old pg_dump and without docker.
const _noDocker = '''
import sys
sys.path.insert(0, 'scripts')
import backup
backup.major_of, backup.shutil.which = lambda _: 16, lambda _: None
class Db: psql = ['psql']
try: backup.pg_dump(Db, 17)
except backup.CannotLook as e: print(e)
''';

const _head = '''
--
-- PostgreSQL database dump
--

\\restrict Yk3

-- Dumped from database version 17.6

SET statement_timeout = 0;
SET client_encoding = 'UTF8';
SELECT pg_catalog.set_config('search_path', '', false);

''';

/// A dump as pg_dump writes it, with these [rows] per table and a counter.
String _dump(Map<String, List<String>> rows) => [
  _head.trimLeft(),
  for (final MapEntry(key: table, value: lines) in rows.entries)
    'COPY "${table.replaceAll('.', '"."')}" ("id", "name") FROM stdin;\n${lines.map((l) => '$l\n').join()}\\.\n\n',
  'SELECT pg_catalog.setval(\'"public"."events_seq"\', 41, true);\n',
  '\\unrestrict Yk3\n\n',
].join();

const _rows = {
  'auth.users': ['u1\tAna'],
  'auth.identities': <String>[],
  'public.workspaces': ['w1\tHouse', 'w2\tMill\\nand yard'],
  'public.invoices': ['i1\t7', r'i2\t\\.', 'i3\t9'],
};
const _counts = {'auth.users': 1, 'auth.identities': 0, 'public.workspaces': 2, 'public.invoices': 3};
const _facts = {
  'postgres': 17, 'at': '2026-12-31T08:00:00+00:00', 'schema': 1569, 'businesses': 2, 'accounts': 1,
  'tables': ['invoices', 'push_config', 'workspaces'],
  'counters': {'events_seq': 'invoices', 'numbers_seq': null, 'push_config_seq': 'push_config'}, 'files': {'avatars': 4, 'floor-plans': 0},
  'rules': ['the bucket avatars', 'the trigger on_auth_user_created on auth.users'],
};
final _new = <String, Object>{..._facts, 'businesses': 0, 'accounts': 0};

void main() {
  late Directory place;
  setUp(() => place = Directory.systemTemp.createTempSync('backup_'));
  tearDown(() => place.deleteSync(recursive: true));
  String folder([String name = 'backup']) => '${place.path}/$name';
  String asked() {
    final log = File('${place.path}/log');
    return log.existsSync() ? log.readAsStringSync() : '';
  }

  /// Runs scripts/backup.py with [arguments] against the stand-ins.
  Future<StandInRun> run(
    List<String> arguments, {
    Map<String, List<String>> dump = _rows,
    Map<String, int> counts = _counts,
    Map<String, Object> facts = _facts,
    int pgDump = 17,
    Map<String, String> more = const {},
  }) {
    final file = File('${place.path}/dump.sql')..writeAsStringSync(_dump(dump));
    if (asked().isNotEmpty) File('${place.path}/log').deleteSync();
    return runWithStandIns(
      ['-c', r'exec python3 -B "$@"', 'bash', '${Directory.current.path}/scripts/backup.py', ...arguments],
      programs: {'psql': _psql, 'pg_dump': _pgDump, 'docker': _docker},
      environment: {
        'BACKUP_DATABASE_URL': 'postgresql://postgres:$_password@db.example.org:5432/postgres',
        'FACTS': jsonEncode(facts), 'COUNTS': jsonEncode(counts), 'DUMP': file.path, 'PG_DUMP': '$pgDump', 'LOG': '${place.path}/log',
        ...more,
      },
    );
  }

  /// A run that ended with [code] and said [words], without the address of the server.
  void ended(StandInRun run, int code, Matcher words) {
    expect(run.exitCode, code, reason: run.output);
    expect(run.output, allOf(words, isNot(contains(_password)), isNot(contains('db.example.org'))));
    expect(run.calls.join('\n'), isNot(contains(_password)), reason: 'a list of processes shows the arguments');
  }

  group('out', () {
    test('writes a folder for its owner only and says what is in it and what is not', () async {
      final made = await run(['out', folder()]);
      ended(made, 0, allOf(contains('2 business(es), 1 account(s), 6 rows of 3 tables, version 1569'), contains('avatars 4'), contains('personal data in plain text')));
      for (final entry in [Directory(folder()), ...Directory(folder()).listSync()]) {
        expect(entry.statSync().mode & 0x3f, 0, reason: entry.path);
      }
      final manifest = jsonDecode(File('${folder()}/manifest.json').readAsStringSync()) as Map<String, dynamic>;
      expect(manifest['rows'], _counts);
      expect(manifest['schema'], 1569);
      expect(asked(), contains('read only'));
      final dump = made.calls.singleWhere((c) => c.startsWith('pg_dump --data-only'));
      expect(dump, allOf(contains('--snapshot=00000003-1'), contains('--table=auth.users'), contains('--exclude-table-data=public.push_config '), contains('--exclude-table-data=public.push_config_seq')));
      expect(dump, allOf(isNot(contains('sessions')), isNot(contains('events_seq')), isNot(contains('numbers_seq'))));
    });

    test('ends with an error and keeps no folder when a table that holds rows is empty or short in the file', () async {
      for (final left in [<String>[], ['i1\t7']]) {
        final made = await run(['out', folder()], dump: {..._rows, 'public.invoices': left});
        ended(made, 1, contains('public.invoices: 3 rows in the database, ${left.length} in the file'));
        expect(Directory(folder()).existsSync(), isFalse);
      }
      final absent = await run(['out', folder()], dump: {..._rows}..remove('public.workspaces'));
      ended(absent, 1, contains('public.workspaces: 2 rows in the database, 0 in the file'));
    });

    test('leaves nothing when pg_dump breaks off or the run is stopped', () async {
      ended(await run(['out', folder()], more: {'BREAKS': '1'}), 2, contains('pg_dump ended with 1'));
      expect(Directory(folder()).existsSync(), isFalse);
      ended(await run(['out', folder()], more: {'SLOW': '1'}), 2, contains('stopped'));
      expect(Directory(folder()).existsSync(), isFalse);
    });

    test('takes the pg_dump of the image when the one of the machine is older than the database', () async {
      final made = await run(['out', folder()], pgDump: 16);
      ended(made, 0, contains('The backup is whole'));
      final docker = made.calls.singleWhere((c) => c.startsWith('docker '));
      expect(docker, allOf(contains('-e PGPASSWORD '), contains('/supabase/postgres:17.')));
      final none = await Process.run('python3', ['-B', '-c', _noDocker]);
      expect('${none.stdout}', contains('no pg_dump that new and no docker'), reason: '${none.stderr}');
    });
  });

  group('in', () {
    test('brings the rows of a backup in one transaction, and the counters last', () async {
      await run(['out', folder()]);
      ended(await run(['in', folder()], facts: _new), 0, allOf(contains('2 business(es), 1 account(s)'), contains('avatars 4')));
      final log = asked();
      final steps = [
        for (final part in ['begin transaction', 'session_replication_role = replica', 'truncate "public"."invoices", "public"."workspaces" cascade',
          'copy "auth"."users"', 'copy "public"."invoices"', 'setval(', 'commit;']) log.indexOf(part),
      ];
      expect(steps, everyElement(isNonNegative), reason: log);
      expect(steps, [...steps]..sort(), reason: log);
      expect(log, isNot(contains('truncate "auth"')), reason: 'an installation with accounts is refused, never emptied');
    });

    test('refuses a file with the schema only, and one from elsewhere, before it asks the database', () async {
      final schema = File('${place.path}/deskilo.sql')
        ..writeAsStringSync('SET statement_timeout = 0;\n\nCREATE TABLE IF NOT EXISTS "public"."invoices" (\n    "id" "uuid"\n);\n\n'
            'CREATE OR REPLACE FUNCTION "public"."f"() RETURNS "void" LANGUAGE "sql" AS \$\$\n  insert into public.invoices values (1);\n\$\$;\n');
      ended(await run(['in', schema.path], facts: _new), 1, allOf(contains('holds the schema only'), contains('not one row'), contains('It is no backup')));
      expect(asked(), isEmpty);
      for (final rows in ['COPY "public"."invoices" ("id") FROM stdin;\n1\n\\.\n', 'INSERT INTO "public"."invoices" ("id") VALUES\n\t(1);\n']) {
        final file = File('${place.path}/data.sql')..writeAsStringSync(rows);
        ended(await run(['in', file.path], facts: _new), 1, contains('no version and no numbers'));
      }
      final packed = File('${place.path}/packed.age')..writeAsBytesSync([0, 255, 10, 7]);
      ended(await run(['in', packed.path], facts: _new), 1, contains('is no backup of this script'));
      ended(await run(['in', folder('absent')], facts: _new), 1, contains('is no folder of a backup'));
      expect(asked(), isEmpty);
    });

    test('takes no row of a file that was changed, cut short or holds a command', () async {
      await run(['out', folder()]);
      final file = File('${folder()}/rows.sql');
      final whole = file.readAsStringSync();
      for (final (text, words) in [
        (whole.replaceFirst('i1\t7', 'i1\t8'), 'changed or cut short'),
        (whole.substring(0, whole.indexOf('i3')), 'in the middle of the rows of public.invoices'),
        (whole.replaceFirst('\\unrestrict', '\\! touch ${place.path}/ran\n\\unrestrict'), 'is none that a backup has'),
        (whole.replaceFirst('SELECT pg_catalog.setval', 'delete from auth.users;\nSELECT pg_catalog.setval'), 'is none that a backup has'),
      ]) {
        file.writeAsStringSync(text);
        ended(await run(['in', folder()], facts: _new), 2, contains(words));
        expect(asked(), isEmpty, reason: words);
      }
      File('${folder()}/manifest.json').deleteSync();
      ended(await run(['in', folder()], facts: _new), 1, contains('no version and no numbers'));
    });

    test('writes only into a new installation of the same version, made by the migrations', () async {
      await run(['out', folder()]);
      for (final (facts, words) in <(Map<String, Object>, String)>[
        ({..._new, 'businesses': 1}, 'only into a new installation'),
        ({..._new, 'accounts': 1}, 'only into a new installation'),
        ({..._new, 'schema': 1570}, 'version 1569 and this installation of version 1570'),
        ({..._new, 'rules': ['the bucket avatars']}, 'is missing: the trigger on_auth_user_created on auth.users'),
        ({..._new, 'tables': ['push_config', 'workspaces']}, 'public.invoices does not travel'),
        ({..._new, 'counters': {'events_seq': 'push_config'}}, 'the counter events_seq does not travel'),
      ]) {
        ended(await run(['in', folder()], facts: facts), 1, contains(words));
        expect(asked(), allOf(isNot(contains('truncate')), isNot(contains('copy ')), isNot(contains('commit;'))), reason: words);
      }
    });

    test('keeps nothing when a table has another number of rows, a row is refused or the end is not heard', () async {
      await run(['out', folder()]);
      ended(await run(['in', folder()], facts: _new, counts: {..._counts, 'public.invoices': 2}), 1, contains('public.invoices: 3 rows in the backup, 2 here'));
      expect(asked(), allOf(isNot(contains('commit;')), isNot(contains('setval('))));
      ended(await run(['in', folder()], facts: _new, more: {'REFUSED': 'copy "public"."workspaces"'}), 2, contains('public.workspaces: the database refused a question (SQLSTATE 23505); nothing was kept'));
      expect(asked(), isNot(contains('commit;')));
      ended(await run(['in', folder()], facts: _new, more: {'REFUSED': 'commit;'}), 2, contains('at the very end: call it again'));
    });
  });

  test('the address is read from the environment only, and an address in --psql is refused without being said', () async {
    ended(await run(['out', folder()], more: {'BACKUP_DATABASE_URL': ''}), 2, contains('BACKUP_DATABASE_URL'));
    ended(await run(['out', folder(), '--psql', 'psql postgresql://x:$_password@db.example.org/y']), 2, contains('--psql is for a command'));
    // docker exec is asked for psql and for pg_dump in the same words.
    final beside = await run(['out', folder(), '--psql', 'env INSIDE=1 psql -U postgres'], more: {'BACKUP_DATABASE_URL': ''});
    ended(beside, 0, contains('The backup is whole'));
    expect(beside.calls, anyElement(startsWith('pg_dump -U postgres --data-only')));
  });

  test('the image of the script holds the Postgres of the installations', () {
    final image = RegExp(r"/supabase/postgres:(\d+)\.").firstMatch(File('scripts/backup.py').readAsStringSync())![1];
    final major = RegExp(r'^major_version = (\d+)$', multiLine: true).firstMatch(File('supabase/config.toml').readAsStringSync())![1];
    expect(image, major);
  });

  test('the database job runs the drill that uses the script', () {
    final jobs = (loadYaml(File('.github/workflows/quality.yml').readAsStringSync()) as YamlMap)['jobs'] as YamlMap;
    final runs = [for (final step in (jobs['database'] as YamlMap)['steps'] as YamlList) '${(step as YamlMap)['run'] ?? ''}'];
    expect(runs, contains('bash scripts/restore_check.sh'));
    expect(File('scripts/restore_check.sh').readAsStringSync(), contains('/backup.py'));
  });
}
