// SPDX-License-Identifier: AGPL-3.0-or-later
//
// scripts/business_move.py without a database: where it writes, what it keeps to itself and how it ends. That it copies a
// business whole and finds what does not fit is shown on two real databases by scripts/business_move_check.sh.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'database_stand_ins.dart';

const _script = 'scripts/business_move.py';
const _rule = 'supabase/tests/database/899_what_a_moving_business_takes.sql';
const _business = '00000000-0000-4000-8000-000000000001';

/// The password of the address and the value a business keeps secret: neither may ever be said.
const _password = 'pass-of-the-server';
const _secret = 'sk_marked_value_1';

/// A database that answers from $FACTS and $SECRETS and holds one level named $LEVEL. $DOWN: it is not reached, and psql
/// names the server; $BREAKS: the connection ends in the middle of the copy; $SLOW: the copy waits to be stopped.
const _psql = r'''
SCRIPT=$PPID
in=$(cat)
if [ -n "$DOWN" ]; then echo "connection to server at \"$PGHOST\" failed for $PGPASSWORD" >&2; exit 2; fi
case "$in" in *"read only"*"row_security = off"*) ;; *) echo "it may write" >&2; exit 3 ;; esac
printf '\\@facts\n%s\n' "$FACTS"
case "$in" in *'\\@secrets'*) ;; *) exit 0 ;; esac
printf '\\@secrets\n%s\n' "$SECRETS"
printf '%s\n' "$in" | sed -n "s/^.echo '..@\(.*\)'$/\1/p" | tail -n +3 | while read -r table; do
  printf '\\@%s\n' "$table"
  case "$table" in
    workspaces) printf '00000000-0000-4000-8000-000000000001\tHouse\n' ;;
    levels) printf '00000000-0000-4000-8000-000000000002\t%s\n' "$LEVEL" ;;
    offices)
      if [ -n "$BREAKS" ]; then echo "server closed the connection" >&2; kill -9 $$; fi
      if [ -n "$SLOW" ]; then kill -TERM "$SCRIPT"; sleep 5; fi ;;
  esac
done
''';

/// Every table of the first list with an id, a name and nothing else.
Map<String, Object> _columns() {
  final list = File(_rule).readAsStringSync().split(r'$tables$')[1];
  return {
    for (final line in list.split('\n').where((l) => l.trim().isNotEmpty))
      for (final name in line.split(' | ')[1].split(', '))
        name: {'id': ['uuid', true, false], 'name': ['text', false, false]},
  };
}

/// Runs the script with [arguments] against the stand-in.
Future<StandInRun> _run(List<String> arguments, {String level = 'Ground', Map<String, Object> facts = const {}, Map<String, String> more = const {}}) =>
    runWithStandIns(
      ['-c', r'exec python3 -B "$@"', 'bash', '${Directory.current.path}/$_script', ...arguments],
      programs: {'psql': _psql},
      environment: {
        'BUSINESS_MOVE_DATABASE_URL': 'postgresql://postgres:$_password@db.example.org:5432/postgres',
        'FACTS': jsonEncode({
          'schema': 1493, 'server': _business, 'columns': _columns(), 'flagged': <String>[], 'businesses': [_business],
          'stops': <String>[], 'sequences': <String, int>{}, 'files': <String, int>{},
          'left': {'member_badges': 2}, 'at_rest': <Object>[], 'written_at_rest': ['data_access_log'], ...facts,
        }),
        'SECRETS': jsonEncode([_secret]),
        'LEVEL': level,
        ...more,
      },
    );

/// The run ended with [code] and said [words].
void _ended(StandInRun run, int code, Matcher words) {
  expect(run.exitCode, code, reason: run.output);
  expect(run.output, words);
}

void main() {
  late Directory place;
  setUp(() => place = Directory.systemTemp.createTempSync('business_move_'));
  tearDown(() => place.deleteSync(recursive: true));
  String copy() => '${place.path}/copy';

  test('a copy is a new folder for its owner only, with a manifest', () async {
    final run = await _run(['out', _business, copy()]);
    expect(run.exitCode, 0, reason: run.output);
    expect(run.output, allOf(contains('personal data in plain text'), contains('Delete it'), contains('member_badges: 2 rows stay behind'), isNot(contains(_password))));
    for (final entry in [Directory(copy()), ...Directory(copy()).listSync(recursive: true)]) {
      expect(entry.statSync().mode & 0x3f, 0, reason: entry.path);
    }
    final manifest = jsonDecode(File('${copy()}/manifest.json').readAsStringSync()) as Map<String, dynamic>;
    expect((manifest['tables'] as Map)['levels'], containsPair('rows', 1));
    expect(manifest['at_rest'], isEmpty, reason: 'it did not rest, and the copy says so');
    expect(manifest['written_at_rest'], ['data_access_log']);
  });

  test('a folder that is there, and one in a git working tree, are refused and stay as they are', () async {
    Directory(copy()).createSync();
    File('${copy()}/mine').writeAsStringSync('mine');
    expect((await _run(['out', _business, copy()])).exitCode, 1);
    expect(File('${copy()}/mine').readAsStringSync(), 'mine');
    File('${place.path}/.git').writeAsStringSync('gitdir: elsewhere');
    final run = await _run(['out', _business, '${place.path}/other']);
    _ended(run, 1, contains('git working tree'));
    expect(Directory('${place.path}/other').existsSync(), isFalse);
  });

  test('a stored secret in a text ends the copy, names the column and is not said', () async {
    final run = await _run(['out', _business, copy()], level: 'our key is $_secret, keep it');
    _ended(run, 1, contains('levels.name'));
    expect(run.output, isNot(contains(_secret)));
    expect(Directory(copy()).existsSync(), isFalse);
  });

  test('a run that breaks off or is stopped leaves nothing', () async {
    for (final how in ['BREAKS', 'SLOW']) {
      final run = await _run(['out', _business, copy()], more: {how: '1'});
      expect(run.exitCode, 2, reason: '$how ${run.output}');
      expect(Directory(copy()).existsSync(), isFalse, reason: how);
    }
  });

  test('the address is never said, and never taken as an argument', () async {
    final down = await _run(['out', _business, copy()], more: {'DOWN': '1'});
    _ended(down, 2, allOf(isNot(contains(_password)), isNot(contains('example.org'))));
    final wrong = await _run(['out', _business, copy()], more: {'BUSINESS_MOVE_DATABASE_URL': 'postgresql://u:$_password@h:port/x'});
    _ended(wrong, 2, isNot(contains(_password)));
    final argument = await _run(['out', _business, copy(), '--psql', 'psql postgresql://u:$_password@h/x']);
    _ended(argument, 2, isNot(contains(_password)));
  });

  test('a business that is not there, one tied to another and a table nobody decided about are not copied', () async {
    expect((await _run(['out', _business, copy()], facts: {'businesses': <String>[]})).exitCode, 1);
    final tied = await _run(['out', _business, copy()], facts: {'stops': ['it has orders with another business on this server']});
    _ended(tied, 1, contains('orders with another business'));
    final newer = await _run(['out', _business, copy()], facts: {'columns': {..._columns(), 'brand_new': <String, Object>{}}});
    _ended(newer, 2, contains('brand_new'));
    expect(Directory(copy()).existsSync(), isFalse);
  });

  test('look refuses a copy without its manifest and one that was changed', () async {
    expect((await _run(['out', _business, copy()])).exitCode, 0);
    final levels = File('${copy()}/tables/levels.copy');
    levels.writeAsStringSync('${levels.readAsStringSync()}more\n');
    final changed = await _run(['look', copy()]);
    _ended(changed, 2, contains('levels'));
    File('${copy()}/manifest.json').deleteSync();
    final without = await _run(['look', copy()]);
    _ended(without, 2, contains('manifest'));
  });
}
