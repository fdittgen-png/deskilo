// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4552 -- a migration file and the statements a project's ledger recorded for it agree, or the check names the file:
// an agreeing pair passes; a file changed after its statements were recorded fails with the file, the first differing
// statement and the routine it defines named. Whitespace, comments and the trailing version marker never count.
import 'package:flutter_test/flutter_test.dart';

import '../../tool/migration_drift.dart';
import '../../tool/migration_drift/drift.dart';

const _file = r'''
-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
create table public.notes (id uuid primary key, body text not null);
create or replace function public.note_count(p uuid)
returns int language sql stable as $fn$
  select count(*)::int from public.notes where id = p; -- a semicolon inside a body is not a statement end
$fn$;
insert into public.notes (id, body) values ('00000000-0000-4000-8000-000000000001', 'a; b');
select public.set_deskilo_schema_version(1101);
''';

LedgerEntry _entry(List<String>? statements, {String name = '1101_notes'}) =>
    LedgerEntry(version: '20261201000000', name: name, statements: statements);

void main() {
  test('the statements are cut at semicolons outside quotes, dollar quotes and comments', () {
    final s = splitStatements(_file);
    expect(s, hasLength(4));
    expect(s[1], startsWith('create or replace function public.note_count'));
    expect(
      normalisedStatements(_file)[1],
      contains(
        r'$fn$ select count(*)::int from public.notes where id = p; -- a semicolon inside a body',
      ),
      reason: 'a body is kept whole, its own comments included: the database stores them',
    );
    expect(s[2], contains("'a; b'"));
    expect(
      normalisedStatements(_file),
      hasLength(3),
      reason: 'the trailing version marker is taken off',
    );
  });

  test('an agreeing pair passes, whatever its whitespace, comments and version marker', () {
    final recorded = _file
        .replaceAll('-- risk: additive\n', '')
        .replaceAll('  select', '\tselect')
        .replaceAll(
          'set_deskilo_schema_version(1101)',
          'set_deskilo_schema_version(1099)',
        );
    final finding = compareEntry(_entry([recorded]), _file);
    expect(finding.kind, DriftKind.agrees);
    expect(
      report([finding]),
      'migration ledger agrees with the files: 1 entries',
    );
  });

  test('a file changed after its statements were recorded fails, naming the file, the statement and the routine', () {
    final changed = _file.replaceAll('count(*)::int', 'count(*)::int + 1');
    final finding = compareEntry(_entry([_file]), changed);
    expect(finding.kind, DriftKind.differs);
    expect(finding.statementIndex, 1);
    expect(finding.routines, ['note_count']);
    final text = report([finding]);
    expect(text, contains('1 of 1 entries do not agree'));
    expect(
      text,
      contains(
        '1101_notes.sql differs from the ledger at statement 2 (defines note_count)',
      ),
    );
    expect(text, contains('+ 1'));
  });

  test('a comment added inside a body later runs the same: named apart, not as a difference', () {
    final commented = _file.replaceAll(
      'select count(*)::int from public.notes where id = p;',
      'select count(*)::int -- every note of the person\n    from public.notes where id = p;',
    );
    final finding = compareEntry(_entry([_file]), commented);
    expect(finding.kind, DriftKind.commentsOnly);
    expect(
      report([finding]),
      'migration ledger agrees with the files: 1 entries\n1 differ only in comments inside a body: 1101_notes',
    );
  });

  test('a reformatted file runs the same; a changed string does not', () {
    final rewrapped = _file.replaceAll(
      'public.note_count(p uuid)',
      'public.note_count(\n  p uuid\n)',
    );
    expect(
      compareEntry(_entry([_file]), rewrapped).kind,
      isNot(DriftKind.differs),
    );
    final respaced = _file.replaceAll("'a; b'", "'a;  b'");
    final finding = compareEntry(_entry([_file]), respaced);
    expect(
      finding.kind,
      DriftKind.differs,
      reason: 'whitespace inside a string is part of a value',
    );
    expect(finding.statementIndex, 2);
  });

  test('a dollar tag with digits holds its semicolons; a string continued on the next line is one literal', () {
    const tagged = r"do $d1$ begin perform 1; perform 2; end $d1$;";
    expect(splitStatements(tagged), hasLength(1));
    const one = "comment on table public.notes is 'a note of the person';";
    const continued =
        "comment on table public.notes is 'a note of '\n  'the person';";
    expect(
      compareEntry(_entry([one]), continued).kind,
      isNot(DriftKind.differs),
    );
    expect(
      compareEntry(
        _entry([one]),
        "comment on table public.notes is 'a note of the people';",
      ).kind,
      DriftKind.differs,
    );
  });

  test('a statement the file adds or drops is a difference', () {
    final longer = _file.replaceAll(
      'select public.set_deskilo_schema_version',
      "grant select on public.notes to anon;\nselect public.set_deskilo_schema_version",
    );
    final finding = compareEntry(_entry([_file]), longer);
    expect(finding.kind, DriftKind.differs);
    expect(finding.statementIndex, 3);
    expect(finding.recorded, '(no statement)');
  });

  test('an entry without a file, or without statements, is named as such', () {
    expect(compareEntry(_entry([_file]), null).kind, DriftKind.noFile);
    expect(compareEntry(_entry(null), _file).kind, DriftKind.noStatements);
    expect(compareEntry(_entry(const []), _file).kind, DriftKind.noStatements);
    expect(
      report([
        compareEntry(_entry([_file], name: '0042_gone'), null),
      ]),
      contains('0042_gone: recorded on 20261201000000, no file of that name'),
    );
  });

  test('after the ledger\'s last numbered entry, each file is checked against the digest recorded when it was applied', () {
    final ledger = [
      _entry([_file], name: '0871_stock'),
      _entry([_file], name: '9999_grants'),
      _entry([_file], name: 'early_named'),
    ];
    final gap = afterLedger(
      ledger,
      {
        '0871_stock.sql': 'a',
        '0872_kept.sql': 'b',
        '0873_edited.sql': 'c',
        '0874_draft.sql': 'd',
        'readme.sql': 'e',
      },
      {'0871_stock.sql': 'a', '0872_kept.sql': 'b', '0873_edited.sql': 'x'},
    );
    expect(gap.lastEntry, '0871_stock');
    expect(gap.recorded, ['0872_kept.sql']);
    expect(gap.changed, ['0873_edited.sql']);
    expect(gap.unrecorded, ['0874_draft.sql']);
    expect(
      gap.describe(),
      'the ledger ends at 0871_stock; of the 3 files after it, 1 recorded in supabase/APPLIED.sha256 with the digest they have '
      'now; 1 recorded with another digest: 0873_edited.sql; 1 not recorded (0874_draft.sql)',
    );
  });

  test(
    'the ledger reads as `supabase db query` prints it, or as a plain list',
    () {
      final rows = [
        {
          'version': '20261201000000',
          'name': '1101_notes',
          'statements': [_file],
        },
        {'version': '20261201000001', 'name': '1102_more', 'statements': null},
      ];
      expect(
        parseLedger({'rows': rows, 'warning': 'untrusted'}).map((e) => e.name),
        ['1101_notes', '1102_more'],
      );
      expect(parseLedger(rows).last.statements, isNull);
      expect(() => parseLedger('nope'), throwsFormatException);
    },
  );
}
