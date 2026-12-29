// SPDX-License-Identifier: AGPL-3.0-or-later
//
// scripts/business_move.py without a database: where it writes, what it keeps to itself and how it ends. That it copies a
// business whole, finds what does not fit and brings the business in is shown on two real databases by
// scripts/business_move_check.sh and scripts/business_move_in_check.sh.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/pg_code.dart';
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
if [ -n "$BUSINESS_MOVE_SERVICE_KEY" ]; then echo "it has the key of the storage" >&2; exit 3; fi
in=$(cat)
if [ -n "$DOWN" ]; then echo "connection to server at \"$PGHOST\" failed for $PGPASSWORD" >&2; exit 2; fi
case "$in" in *"read only"*"row_security = off"*) ;; *) echo "it may write" >&2; exit 3 ;; esac
printf '\\@facts\n%s\n' "$FACTS"
case "$in" in *'\\@secrets'*) ;; *) exit 0 ;; esac
printf '\\@secrets\n%s\n' "$SECRETS"
printf '\\@answers\n%s\n' '{"signatures": {}, "books": [], "computed": {}}'
printf '\\@figures\n%s\n' "$FIGURES"
printf '%s\n' "$in" | sed -n "s/^.echo '..@\(.*\)'$/\1/p" | tail -n +5 | while read -r table; do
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

/// The figures of the business for the sheet of its owner.
const _figures = {
  'name': 'House', 'language': 'de', 'environment': 'prod', 'counts': {'people': 3, 'rest': 1}, 'uncosted': 0,
  'money': {'books': {'EUR': 1250}, 'stock': <String, int>{}, 'open': <String, int>{}, 'refund': <String, int>{}}, 'digits': {'EUR': 2}, 'numbers': <String, String>{},
};

/// Runs the script with [arguments] against the stand-in.
Future<StandInRun> _run(List<String> arguments, {String level = 'Ground', Map<String, Object> facts = const {}, Map<String, String> more = const {}}) =>
    runWithStandIns(
      ['-c', r'exec python3 -B "$@"', 'bash', '${Directory.current.path}/$_script', ...arguments],
      programs: {'psql': _psql},
      environment: {
        'BUSINESS_MOVE_DATABASE_URL': 'postgresql://postgres:$_password@db.example.org:5432/postgres',
        'FACTS': jsonEncode({
          'schema': 1493, 'server': _business, 'columns': _columns(), 'flagged': <String>[], 'businesses': [_business], 'owner': _business,
          'stops': <String>[], 'sequences': <String, int>{}, 'files': <String, int>{},
          'now': '2026-12-28T12:00:00+00:00', 'left': {'member_badges': 2}, 'connections': [{'kind': 'boards', 'name': '', 'count': 2}], 'at_rest': <Object>[], 'written_at_rest': ['data_access_log'], ...facts,
        }),
        'SECRETS': jsonEncode([_secret]),
        'FIGURES': jsonEncode({'at': '2026-12-28T12:00:00Z', 'rooms': {_business: _figures}}),
        'LEVEL': level,
        ...more,
      },
    );

/// Runs [program], which may read [argument], with the parts of the script at hand and returns the lines it prints.
Future<List<String>> _parts(String program, [String argument = '']) async {
  final run = await Process.run('python3', ['-B', '-c', 'import sys\nsys.path.insert(0, "scripts")\n$program', argument]);
  expect(run.exitCode, 0, reason: '${run.stderr}');
  return const LineSplitter().convert(run.stdout as String);
}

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
    expect(run.output, allOf(contains('personal data in plain text'), contains('Delete it'), contains('The files are missing'), contains('member_badges: 2 rows stay behind'), isNot(contains(_password))));
    for (final entry in [Directory(copy()), ...Directory(copy()).listSync(recursive: true)]) {
      expect(entry.statSync().mode & 0x3f, 0, reason: entry.path);
    }
    final manifest = jsonDecode(File('${copy()}/manifest.json').readAsStringSync()) as Map<String, dynamic>;
    expect((manifest['tables'] as Map)['levels'], containsPair('rows', 1));
    expect(manifest['at_rest'], isEmpty, reason: 'it did not rest, and the copy says so');
    expect(manifest['written_at_rest'], ['data_access_log']);
  });

  test('the copy has a sheet for the owner, named at the end and not printed, with the figures the manifest keeps', () async {
    final run = await _run(['out', _business, copy()]);
    _ended(run, 0, allOf(contains('owner-sheet-old-server.txt'), isNot(contains('12,50'))));
    final sheet = File('${copy()}/owner-sheet-old-server.txt');
    expect(sheet.statSync().mode & 0x1ff, 0x180, reason: 'read and written by its owner only');
    final text = sheet.readAsStringSync();
    expect(text, startsWith('House\n'));
    expect(text, allOf(contains('alter Server, ${_business.substring(0, 8)}'), contains('eine Probe'), contains(RegExp(r'Personen +3\n')), contains(RegExp(r' 12,50 EUR\n'))));
    final manifest = jsonDecode(File('${copy()}/manifest.json').readAsStringSync()) as Map<String, dynamic>;
    expect((manifest['figures'] as Map)['rooms'], {_business: _figures});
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

  test('with the address and the key of the storage the files are in the copy, and look asks for both', () async {
    final storage = Directory('${place.path}/storage')..createSync();
    File('${storage.path}/floor-plans/${Uri.encodeComponent('$_business/Plan Süd')}')
      ..createSync(recursive: true)
      ..writeAsStringSync('plan');
    final server = await Process.start('python3', ['-B', 'scripts/lib/storage_stand_in.py', storage.path, 'a-service-key']);
    addTearDown(server.kill);
    final address = await server.stdout.transform(utf8.decoder).transform(const LineSplitter()).first;
    final both = {'BUSINESS_MOVE_STORAGE_URL': address, 'BUSINESS_MOVE_SERVICE_KEY': 'a-service-key'};
    final columns = {..._columns(), 'levels': {'background_path': ['text', false, false], 'id': ['uuid', true, false]}};
    final run = await _run(['out', _business, copy()], facts: {'files': {'floor-plans': 1}, 'columns': columns}, more: both);
    _ended(run, 0, allOf(contains('1 files of the business are in it, 4 bytes'), contains('levels.background_path: 1 file(s)'), isNot(contains('Süd')), isNot(contains('a-service-key'))));
    expect(File('${copy()}/files/000000').readAsStringSync(), 'plan');
    final made = jsonDecode(File('${copy()}/manifest.json').readAsStringSync()) as Map<String, dynamic>;
    expect(made['files_listed_at'], startsWith('2026-12-28T12:0'));
    _ended(await _run(['look', copy()]), 2, contains('BUSINESS_MOVE_STORAGE_URL and BUSINESS_MOVE_SERVICE_KEY of this server have to be given'));
    final wrong = await _run(['out', _business, '${copy()}2'], facts: {'files': {'floor-plans': 2}}, more: both);
    _ended(wrong, 2, contains('is another server'));
    expect(Directory('${copy()}2').existsSync(), isFalse);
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
    final tied = await _run(['out', _business, copy()], facts: {
      'stops': ['an order is not finished: sales order SO-7 of the business x, purchase order 2026-0004 of this business', 'the link with the business x is still open']
    });
    _ended(tied, 1, allOf(contains('sales order SO-7 of the business x, purchase order 2026-0004 of this business'), contains('the link with the business x')));
    final newer = await _run(['out', _business, copy()], facts: {'columns': {..._columns(), 'brand_new': <String, Object>{}}});
    _ended(newer, 2, contains('brand_new'));
    expect(Directory(copy()).existsSync(), isFalse);
  });

  test('the server says what is open with a neighbour; a shared row alone stops no copy, and none may be there on arrival', () async {
    final said = await _parts(r'''
from lib.business_copy import lists
from lib.business_move_out import facts
from lib.business_move_proof import tied
rule = lists()
asked = facts(rule, '00000000-0000-4000-8000-000000000001')[1]
print('public.business_move_unfinished(' in asked, any(f'public."{name}"' in asked for name, _ in rule.shared), len(rule.shared))
class Talk:
    def ask(self, sql):
        return [name for name, _ in rule.shared if f'public."{name}"' in sql]
print(sorted(tied(Talk(), rule, 'array[]::uuid[]')) == sorted(name for name, _ in rule.shared))
''');
    expect(said, ['True False 8', 'True']);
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

  test('a manifest with a part of another kind is refused before the server is asked', () async {
    expect((await _run(['out', _business, copy()])).exitCode, 0);
    final file = File('${copy()}/manifest.json');
    final good = file.readAsStringSync();
    final changes = <String, Object?>{
      'server': '${_business.replaceAll('-', '')}\n', 'made_at': 'yesterday', 'owner': 7, 'schema': '1493', 'businesses': ['x'],
      'sequences': {'a b': 1}, 'files_not_here': {'levels': -1}, 'answers': <String>[], 'move': {'business': _business, 'place': _business, 'server': _business, 'release': 'a' * 64, 'people': {_business: 'the code itself'}}, 'at_rest': [<String, Object>{}], 'more': 1, 'figures': {'at': "2026'", 'rooms': {_business: _figures}}, 'buckets': {'floor-plans': [1]},
      'files': [{'bucket': 'floor-plans', 'path': '$_business/../plan', 'size': 1, 'type': 'image/png', 'sha256': 'a' * 64}],
    };
    for (final MapEntry(key: name, value: part) in changes.entries) {
      file.writeAsStringSync(jsonEncode({...jsonDecode(good) as Map<String, dynamic>, name: part}));
      final run = await _run(['look', copy()], more: {'DOWN': '1'});
      _ended(run, 2, contains('the manifest is not one this script writes'));
    }
    file.writeAsStringSync(good);
    _ended(await _run(['look', copy()], more: {'DOWN': '1'}), 2, isNot(contains('manifest')));
  });

  test('a manifest that lists another business than its rows is refused before the server is asked', () async {
    expect((await _run(['out', _business, copy()])).exitCode, 0);
    final file = File('${copy()}/manifest.json');
    final manifest = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    file.writeAsStringSync(jsonEncode({...manifest, 'businesses': [_business, '00000000-0000-4000-8000-000000000009']}));
    for (final step in [['look', copy()], ['in', copy(), '--owner', _business], ['clear-files', copy()]]) {
      _ended(await _run(step, more: {'DOWN': '1'}), 2, contains('not the businesses of its rows'));
    }
  });

  test('the codes of a copy are those of its members with a sign-in, one for a person', () async {
    final said = await _parts(r'''
from types import SimpleNamespace
from lib.business_copy import NULL, CannotLook
from lib.business_move_rows import Rows
a, b, other = 'a' * 64, 'b' * 64, 'c' * 64
def prints(people):
    rows = Rows.__new__(Rows)
    rows.members = {'m1': {'user_id': 'ann'}, 'm2': {'user_id': 'ann'}, 'm3': {'user_id': 'ben'}, 'm4': {'user_id': NULL}}
    rows.copy = SimpleNamespace(manifest={'move': people if people is None else {'people': people}})
    try:
        return len(rows._prints())
    except CannotLook:
        return 'refused'
for people in [None, {}, {'m1': a, 'm2': a, 'm3': b}, {'m1': a, 'm3': a}, {'m1': a, 'm2': b}, {'m4': a}, {'m9': other}]:
    print(prints(people))
''');
    expect(said, ['0', '0', '3', 'refused', 'refused', 'refused', 'refused']);
  });

  test('only whole lines with every field are sent as rows', () async {
    final said = await _parts(r'''
from lib.business_copy import CannotLook, Talk
sent = []
talk = Talk(None, None)
talk.lines = lambda *parts: sent.extend(parts) or iter(())
talk.load('levels', ['id', 'name'], ['1\tGround\n', '2\ta \\\\ b\\n\n', '3\t\\N\n'])
print(len(sent))
for row in ['1\n', '1\ta\tb\n', '1\ta', '1\ta\n2\tb\n', '\\.\n', '1\t\\.\n', '1\ta\rb\n', '1\ta\\\n', '1\t\\q\n', '1\ta\0\n']:
    try:
        talk.load('levels', ['id', 'name'], ['0\tfirst\n', row])
        print('sent', repr(row))
    except CannotLook:
        pass
print(len(sent))
''');
    expect(said, ['5', '5']);
  });

  test('an id is found in every form the database takes, and a column of ids holds one form', () async {
    final said = await _parts(r'''
from lib.business_ids import as_written, ids_in
one = '0a1b2c3d-4e5f-4000-8000-00000000d0e3'
bare, escaped = one.replace('-', ''), chr(92) + 'u0030'
forms = [one, one.upper(), bare, '{' + bare.upper() + '}', '-'.join(bare[i:i + 4] for i in range(0, 32, 4)), 'f' + bare, 'by' + escaped + one[1:], chr(92) + escaped + bare[1:]]
print(all(one in ids_in(form) for form in forms), ids_in('no id, 0a1b2c3d'))
print([as_written('uuid', form) for form in ['\\N', *forms]].count(True), as_written('text', bare))
print(as_written('uuid[]', '{' + one + ',NULL}'), as_written('uuid[]', '{' + bare + '}'), as_written('uuid[]', '{}'))
''');
    expect(said, ['True set()', '2 True', 'True False True']);
  });

  test('a server that keeps its triggers on is named in a sentence, with what it means', () async {
    final said = await _parts(r'''
from lib.business_copy import CannotLook, Refused
from lib.business_move_in import switch_triggers_off
class Talk:
    def __init__(self, state): self.state = state
    def ask(self, sql):
        failed = CannotLook('the database said no')
        failed.state = self.state
        raise failed
for state in [sys.argv[1], '57014']:
    try:
        switch_triggers_off(Talk(state))
    except Refused as e:
        print(*e.args)
    except CannotLook as e:
        print('not looked')
''', PgCode.insufficientPrivilege);
    expect(said, [allOf(contains('session_replication_role'), contains('nothing was written')), 'not looked']);
  });
}
