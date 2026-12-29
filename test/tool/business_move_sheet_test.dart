// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet for the owner that scripts/business_move.py writes on both servers, without a database: what stands on it, that a figure
// that differs is marked and stops "in", and who can read the file. That the figures are those of the app is shown on two real
// databases by scripts/business_move_in_check.sh.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A copy and a server that answers with [there], for the programs below. The folder is the argument.
const _given = r'''
import copy as copies, json, os, pathlib, stat, sys
from lib.business_copy import CannotLook, Refused
from lib import business_move_sheet as sheet
room = '00000000-0000-4000-8000-000000000001'
folder = pathlib.Path(sys.argv[1])
full = {'name': 'House', 'language': 'en', 'environment': 'prod', 'counts': {'people': 12, 'invoices': 1412, 'rest': 7}, 'files': 2, 'uncosted': 0,
        'money': {'books': {'EUR': -123450}, 'stock': {'EUR': 5}, 'open': {'EUR': 0, 'JPY': 1500}, 'refund': {}}, 'digits': {'EUR': 2, 'JPY': 0},
        'numbers': {'invoice': 'INV-2026-0017', 'tickets': '4'}}
empty = {**full, 'counts': {'people': 1}, 'files': 0, 'money': {'books': {}, 'stock': {}, 'open': {}, 'refund': {}}, 'digits': {}, 'numbers': {}}
def manifest(one, **more):
    return {'made_at': '2026-12-28T12:00:00Z', 'server': '0a0a0a0a-0000-4000-8000-000000000001', 'move': None, 'businesses': [room],
            'files': [{'bucket': 'floor-plans', 'path': room + '/' + n} for n in 'ab'] if one['files'] else [], 'files_not_here': {},
            'figures': {'at': '2026-12-28T12:00:00Z', 'rooms': {room: copies.deepcopy(one)}}, **more}
class Rule:
    """No list is needed: the answer is given."""
    changes, tables = {}, {}
    def condition(self, table, rooms): return 'true'
class Copy:
    def __init__(self, m): self.folder, self.rule, self.manifest, self.held = folder, Rule(), m, m['files'] or []
class Talk:
    """The new server: it answers the question for the figures and the one for the files."""
    def __init__(self, one): self.one = {k: v for k, v in one.items() if k != 'files'}; self.files = one['files']
    def ask(self, sql):
        return [str(self.files)] if 'storage.objects' in sql else [json.dumps({'at': '2026-12-28T12:00:00Z', 'rooms': {room: self.one}})]
there = {'columns': {}, 'server': '0b0b0b0b-0000-4000-8000-000000000001'}
print_of = 'abcdef0123456789'
def old(one, **more): return sheet.of_out(manifest(one, **more), print_of)
def new(one, then=None, **more): return sheet.of_in(Talk(one), Copy(manifest(then or one, **more)), there, print_of)
''';

/// Runs [program] after [_given] with [folder] and returns what it prints.
Future<String> _said(String program, Directory folder) async {
  final run = await Process.run('python3', ['-B', '-c', 'import sys\nsys.path.insert(0, "scripts")\n$_given\n$program', folder.path], stdoutEncoding: utf8);
  expect(run.exitCode, 0, reason: '${run.stderr}');
  return run.stdout as String;
}

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('business_sheet_'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('the same business gives the same two sheets apart from server and day', () async {
    final said = await _said(r'''
a, (b, apart) = old(full), new(full)
print(apart, [(x, y) for x, y in zip(a.splitlines(), b.splitlines()) if x != y and not x.split()[0] in ('Server', 'Day')], len(a.splitlines()) == len(b.splitlines()))
print(a)
''', folder);
    expect(said, startsWith('[] [] True'));
    expect(said, matches(RegExp(r'Server +old server, 0a0a0a0a\n')));
    expect(said, matches(RegExp(r'Day +2026-12-28\n')));
    expect(said, matches(RegExp(r'Copy +abcdef01, a test\n')));
    expect(said, matches(RegExp(r'People +12\n')));
    expect(said, matches(RegExp(r'Invoices +1,412\n')));
    expect(said, matches(RegExp(r'Files +2\n')));
    expect(said, matches(RegExp(r'Balance of the books[^\n]* -1,234\.50 EUR\n')));
    expect(said, matches(RegExp(r'Open amounts of customers +0\.00 EUR\n')));
    expect(said, matches(RegExp(r'Open amounts of customers +1,500 JPY\n')), reason: 'a yen has no decimals');
    expect(said, matches(RegExp(r'Invoice +INV-2026-0017\n')));
    expect(said, matches(RegExp(r'tickets +4\n')), reason: 'a kind the tool has no word for keeps its own name');
    expect(said, isNot(contains('!')));
  });

  test('a sum, a count, a number and a file that differ are marked, with what the old server had', () async {
    final said = await _said(r'''
other = copies.deepcopy(full)
other['money']['books']['EUR'] = 100
other['counts'].pop('invoices')
other['numbers']['invoice'] = 'INV-2026-0016'
other['files'] = 1
text, apart = new(other, full)
print(apart)
print(text)
''', folder);
    final lines = const LineSplitter().convert(said);
    expect(lines.first, "['invoices', 'files', 'books EUR', 'number of invoice']");
    final marked = lines.where((l) => l.startsWith('! ')).toList();
    expect(marked, hasLength(4));
    expect(marked[0], allOf(contains('Invoices'), contains('-'), endsWith('old server: 1,412')));
    expect(marked[2], allOf(contains('1.00 EUR'), endsWith('old server: -1,234.50 EUR')));
    expect(said, contains('4 line(s) differ'));
  });

  test('a figure that differs stops "in" before anything is kept, and the sheet stays in the folder', () async {
    final said = await _said(r'''
from lib import business_move_in as bring
other = copies.deepcopy(full)
other['money']['stock']['EUR'] = 6
def run(one, found):
    try:
        text = bring.figures_fit(Talk(one), Copy(manifest(full)), there, print_of, found, 'nothing was kept')
        print('passed', 'Balance' in text, os.listdir(folder))
    except Refused as e:
        print(*e.args, sep=' / ')
run(full, [])
run(full, ['seats: 1 row(s) are not as they were copied'])
run(other, [])
print((folder / sheet.NEW).read_text().count('! '), oct(stat.S_IMODE(os.stat(folder / sheet.NEW).st_mode)))
class Broken(Talk):
    def ask(self, sql): raise CannotLook('a question was refused')
bring.figures_fit.__globals__['of_in'] = lambda *_: Broken(full).ask('')
run(full, ['seats: 1 row(s) are not as they were copied'])
''', folder);
    final lines = const LineSplitter().convert(said);
    expect(lines[0], 'passed True []');
    expect(lines[1], 'seats: 1 row(s) are not as they were copied / nothing was kept');
    expect(lines[2], allOf(contains('stock EUR'), contains('owner-sheet-new-server.txt'), endsWith('nothing was kept'), isNot(contains('0.06'))));
    expect(lines[3], '1 0o600');
    expect(lines[4], lines[1], reason: 'a figure that cannot be read does not hide the fault behind it');
  });

  test('a business without invoices, stock and files has no line for them', () async {
    final said = await _said("print(old(empty), end='')", folder);
    expect(said, contains('People'));
    for (final word in ['Invoices', 'Stock', 'Open amounts', 'Files', 'Balance', 'Last numbers', 'EUR']) {
      expect(said, isNot(contains(word)), reason: word);
    }
    expect(said, isNot(matches(RegExp(r' 0( |\n)'))));
  });

  test('files that were not copied are missing on both sheets and stop nothing', () async {
    final said = await _said(r'''
none = {**full, 'files': None}
text, apart = new(none, none, files=None, files_not_here={'floor-plans': 3})
print(apart, text)
''', folder);
    expect(said, startsWith('[]'));
    expect(said, matches(RegExp(r'Files +not in this copy\n')));
  });

  test('the test room has its own part after the live one', () async {
    final said = await _said(r'''
m = manifest(full)
m['figures']['rooms'] = {'00000000-0000-4000-8000-000000000000': {**empty, 'environment': 'test', 'name': 'House (test)'}, **m['figures']['rooms']}
print(sheet.of_out(m, print_of))
''', folder);
    expect(said.indexOf('Test room'), greaterThan(said.indexOf('INV-2026-0017')));
    expect('People'.allMatches(said), hasLength(2));
  });

  test('every language has every word, and an unknown one reads English', () async {
    final said = await _said(r'''
from lib.business_move_words import WORDS, words
print(sorted(WORDS), all(set(w) == set(WORDS['en']) and all(w.values()) for w in WORDS.values()), words('pl') is WORDS['en'])
for language in ('de', 'fr'):
    print(old({**full, 'language': language}))
''', folder);
    expect(said, startsWith("['de', 'en', 'es', 'fr', 'it'] True True"));
    expect(said, matches(RegExp(r'Rechnungen +1\.412\n')));
    expect(said, contains('-1.234,50 EUR'));
    expect(said, contains('-1 234,50 EUR'));
  });

  test('the sheet is for its owner only, replaces an older one and follows no link of the folder', () async {
    final elsewhere = File('${folder.path}/elsewhere')..writeAsStringSync('mine');
    Link('${folder.path}/owner-sheet-new-server.txt').createSync(elsewhere.path);
    final said = await _said(r'''
for text in ('one', 'two'):
    print(sheet.save(folder, sheet.NEW, text).name, (folder / sheet.NEW).is_symlink(), oct(stat.S_IMODE(os.stat(folder / sheet.NEW).st_mode)))
print((folder / sheet.NEW).read_text(), sorted(os.listdir(folder)))
os.chmod(folder, 0o500)
try:
    sheet.save(folder, sheet.NEW, 'three')
except CannotLook as e:
    print(e)
os.chmod(folder, 0o700)
''', folder);
    expect(const LineSplitter().convert(said), [
      'owner-sheet-new-server.txt False 0o600', 'owner-sheet-new-server.txt False 0o600',
      "two ['elsewhere', 'owner-sheet-new-server.txt']", contains('call it again'),
    ]);
    expect(elsewhere.readAsStringSync(), 'mine');
  });

  test('the figures are asked per area, without the rows that wait for a person or that the move makes itself', () async {
    final said = await _said(r'''
from lib.business_copy import lists
columns = {'message_stars': {'user_id': ['uuid', True, False]}, 'events': {'id': ['uuid', True, False]}}
asked = sheet.question(lists(), columns, [room], '2026-12-28T12:00:00Z')
print([t for t in ('members', 'events', 'message_stars', 'workspace_favorites', 'managed_identities', 'business_moves', 'invoices') if f'from public."{t}" where' in asked])
print(asked.count('from public."ledger_entries" where'))
''', folder);
    expect(const LineSplitter().convert(said), ["['members', 'events', 'invoices']", '2']);
  });
}
