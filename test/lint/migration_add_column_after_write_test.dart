// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A migration that adds a column to a table does so before it writes a row of
// that table. The stamp trigger every table carries is prepared, on the first
// write, with the columns the table has then; for the rest of the session it
// rebuilds each new row from that prepared shape, so a column added later in
// the same file is left out and the value written to it is lost, with no error.
//
// The rule reads the file's own statements, in their order: comments and the
// bodies of the functions a file creates are left out (creating a function runs
// nothing), a `do` block counts (it runs where it stands). A write made by a
// function the file calls is not seen.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The migrations that broke the rule before it existed: applied files, never
/// rewritten. None did when the rule was written, so the list is empty; a new
/// file is corrected, never listed.
const _before = <String>{};

final _comment = RegExp(r'--[^\n]*|/\*.*?\*/', dotAll: true);

/// A function or procedure with its dollar-quoted body.
final _routine = RegExp(
  r'\bcreate\s+(?:or\s+replace\s+)?(?:function|procedure)\b.*?\bas\s+(\$\w*\$).*?\1',
  caseSensitive: false,
  dotAll: true,
);

/// `alter table T … add [column] C`, also as a later action of the statement.
/// A constraint is not a column.
final _addColumn = RegExp(
  r'\balter\s+table\s+(?:if\s+exists\s+)?(?:only\s+)?(?:public\.)?"?(\w+)"?\s+'
  r'(?:[^;]*?,\s*)?add\s+(?:column\b|(?!constraint\b|primary\b|unique\b|check\b|foreign\b|exclude\b)\w)',
  caseSensitive: false,
);

/// The tables [sql] adds a column to after it wrote a row of them.
List<String> columnsAddedAfterWrite(String sql) {
  // Comments go first: one may hold a `;` or a dollar quote of its own.
  final code = sql.replaceAll(_comment, '').replaceAll(_routine, '');
  return [
    for (final add in _addColumn.allMatches(code))
      if (RegExp(
        '\\b(?:insert\\s+into|update|merge\\s+into)\\s+(?:only\\s+)?(?:public\\.)?"?${add.group(1)}"?(?!\\w)',
        caseSensitive: false,
      ).hasMatch(code.substring(0, add.start)))
        add.group(1)!.toLowerCase(),
  ];
}

void main() {
  test('a migration adds its columns before it writes to the table', () {
    final files = sqlFiles('supabase/migrations');
    expect(files.length, greaterThan(1000), reason: 'the migrations are found');
    final found = <String, List<String>>{};
    for (final file in files) {
      final tables = columnsAddedAfterWrite(file.readAsStringSync());
      if (tables.isNotEmpty) found[file.uri.pathSegments.last] = tables;
    }
    expect(
      {
        for (final e in found.entries)
          if (!_before.contains(e.key)) e.key: e.value,
      },
      isEmpty,
      reason: 'the values written to the new column would be lost: move the '
          'alter table above the first insert or update of that table, or put '
          'the column in a migration of its own',
    );
    expect(_before.difference(found.keys.toSet()), isEmpty,
        reason: 'listed and no longer needed: take it out');
  });

  group('the rule', () {
    test('refuses a column added after an insert or an update', () {
      expect(
        columnsAddedAfterWrite('''
insert into public.items (name) values ('a');
alter table public.items add column colour text;
update public.items set colour = 'red';
'''),
        ['items'],
      );
      expect(
        columnsAddedAfterWrite('''
do \$x\$ begin update only items set name = 'b'; end \$x\$;
ALTER TABLE IF EXISTS items ALTER name SET NOT NULL, ADD COLUMN IF NOT EXISTS colour text;
'''),
        ['items'],
      );
      expect(
        columnsAddedAfterWrite(
            "insert into items (name) values ('a'); alter table items add colour text;"),
        ['items'],
      );
    });

    test('accepts the column first, and a write to another table', () {
      expect(
        columnsAddedAfterWrite('''
insert into public.items_archive (name) values ('a');
alter table public.items add column colour text;
insert into public.items (name, colour) values ('a', 'red');
'''),
        isEmpty,
      );
    });

    test('a constraint, a comment and a function body are no such write', () {
      expect(
        columnsAddedAfterWrite('''
update public.items set name = 'b';
alter table public.items add constraint items_named check (name <> '');
'''),
        isEmpty,
      );
      expect(
        columnsAddedAfterWrite('''
-- insert into public.items (name) values ('a');
create or replace function public.fill() returns void language sql as \$fn\$
  insert into public.items (name) values ('a');
\$fn\$;
alter table public.items add column colour text;
'''),
        isEmpty,
      );
    });
  });
}
