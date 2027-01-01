// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4677 -- every column a server read or write names exists in the schema. Class booking ordered by `created_at`, but
// `session_bookings` has `created_datetime`: the server answered 400 and the page showed its error for everyone. A fake
// answers what its test says, and the release check reads only released apps; this reads the app as it stands: the
// columns of each `from('t')` chain (select, order, filters, insert, update) against the data dictionary and what the
// migrations of the tree add to it.
//
// #5918 -- and every column it reads may be read by somebody signed in: the list of receipts compared two columns of the
// stock that exist and are closed, so the server refused the question each time and a hint was missing for everyone.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/consumer_contract.dart';
import '../../tool/consumer_contract/extract.dart';
import 'lint_sources.dart';
import 'server_columns.dart';

Map<String, ({Set<String> columns, Map<String, String> sites})> _touched(
  ConsumerContract c,
) => {
  for (final t in c.tables.values) t.name: (columns: t.columns, sites: t.sites),
};

void main() {
  final migrations = [
    for (final f in sqlFiles('supabase/migrations')) f.readAsStringSync(),
  ];
  final system = {
    for (final m in RegExp(r"'([a-z_]+)'").allMatches(
      RegExp(r'function public\.system_column_names\(\)[^;]*;')
          .allMatches(migrations.join('\n'))
          .last
          .group(0)!,
    ))
      m.group(1)!,
  };

  test(
    'every column the app names on a table is a column of that table (#4677)',
    () {
      final dictionary = dictionaryColumns(
        File('docs/database/columns.csv').readAsStringSync(),
      );
      final tree = migrationColumns(migrations, system: system);
      final contract = extractTree(Directory.current.path);
      expect(dictionary, isNotEmpty);
      expect(contract.tables, isNotEmpty);
      expect(system, contains('created_datetime'));
      expect(
        unknownColumns(
          _touched(contract),
          dictionary: dictionary,
          added: tree.columns,
          views: tree.views,
        ),
        isEmpty,
        reason:
            'a column the server does not have answers 400 for everyone: name the column the table has '
            '(docs/database/columns.csv, or the migration that adds it)',
      );
    },
  );

  test('every column the app reads may be read by somebody signed in (#5918)', () {
    final tree = migrationColumns(migrations, system: system);
    final dictionary = dictionaryColumns(
      File('docs/database/columns.csv').readAsStringSync(),
    );
    final contract = extractTree(Directory.current.path);
    final grants = File('assets/instance/grants.txt').readAsLinesSync();
    expect(grants.where((l) => l.startsWith('stock_movements.')), isNotEmpty);
    expect(
      closedColumns(
        {for (final t in contract.tables.values) t.name: t.reads},
        grants: grants,
        known: {
          for (final t in contract.tables.keys)
            t: {...?dictionary[t], ...?tree.columns[t]},
        },
      ),
      isEmpty,
      reason:
          'the server refuses the whole question for a column that is closed: read it through a function that checks '
          'who asks, or open the column in a migration when everybody who sees the row may see it',
    );
  });

  group('the check can fail, and names what failed', () {
    List<String> closed(String source) {
      final c = ConsumerContract();
      extractInto(c, 'lib/planted.dart', source);
      return closedColumns(
        {for (final t in c.tables.values) t.name: t.reads},
        grants: const [
          '# a comment',
          'moves.id authenticated select',
          'moves.cost authenticated insert',
          'rooms authenticated select',
        ],
        known: const {
          'moves': {'id', 'cost'},
          'rooms': {'id', 'name'},
        },
      );
    }

    test('a closed column is found where it is selected, compared or ordered by, and so is a question for all', () {
      const closedCost = 'lib/planted.dart:1: moves.cost may not be read by somebody signed in';
      expect(closed("f(c) => c.from('moves').select('id, cost');"), [closedCost]);
      expect(closed("f(c) => c.from('moves').select('id').eq('cost', 1);"), [closedCost]);
      expect(closed("f(c) => c.from('moves').select('id').order('cost');"), [closedCost]);
      const closedAll = 'lib/planted.dart:1: moves.* may not be read by somebody signed in';
      expect(closed("f(c) => c.from('moves').select();"), [closedAll]);
      expect(closed("f(c) => c.from('moves').select('*');"), [closedAll]);
    });

    test('an open table, an open column, a column that is only written and a computed field pass', () {
      expect(
        closed(
          "f(c) => c.from('rooms').select();\n"
          "g(c) => c.from('moves').select('id, worth').eq('id', 1);\n"
          "h(c) => c.from('moves').insert({'cost': 1});",
        ),
        isEmpty,
      );
    });

    final dictionary = dictionaryColumns(
      'schema,object,kind,position,column,type\n'
      'public,session_bookings,table,1,id,uuid\n'
      'public,session_bookings,table,2,state,text\n'
      'public,session_bookings,table,3,created_datetime,timestamptz\n',
    );
    List<String> problems(String source, {List<String> sql = const []}) {
      final c = ConsumerContract();
      extractInto(c, 'lib/planted.dart', source);
      final tree = migrationColumns(
        sql,
        system: {'created_datetime', 'modified_datetime'},
      );
      return unknownColumns(
        _touched(c),
        dictionary: dictionary,
        added: tree.columns,
        views: tree.views,
      );
    }

    test('an order by a column the table does not have', () {
      expect(
        problems(
          "f(c) => c.from('session_bookings').select('id,state').order('created_at', ascending: false);",
        ),
        [
          'lib/planted.dart:1: session_bookings.created_at is not a column of session_bookings',
        ],
      );
    });

    test('the column the table has passes', () {
      expect(
        problems(
          "f(c) => c.from('session_bookings').select('id,state').order('created_datetime', ascending: true);",
        ),
        isEmpty,
      );
    });

    test('a column a migration of the tree adds, or a table it creates with its system columns, passes', () {
      expect(
        problems(
          "f(c) => c.from('session_bookings').select('id,offered_until');\n"
          "g(c) => c.from('new_table').select('id,name,created_datetime').eq('state', 'x');",
          sql: [
            'alter table public.session_bookings add column if not exists offered_until timestamptz;',
            "create table public.new_table (id uuid primary key, name text not null, state text,\n"
                "  constraint new_table_name check (name <> ''));\nselect public.ensure_system_columns('new_table');",
          ],
        ),
        isEmpty,
      );
    });

    test(
      'a computed field the tree defines on the table is a column of it',
      () {
        expect(
          problems(
            "f(c) => c.from('session_bookings').select('id,late_in_force');",
            sql: [
              'create or replace function public.late_in_force(b public.session_bookings) returns boolean '
                  'language sql stable as \$\$ select false \$\$;',
            ],
          ),
          isEmpty,
        );
      },
    );

    test('a column ordered on an embedded table is not this table\'s', () {
      expect(
        problems(
          "f(c) => c.from('session_bookings').select('id, item_units(unit)').order('unit', referencedTable: 'item_units');",
        ),
        isEmpty,
      );
    });

    test('a table the schema does not have', () {
      expect(problems("f(c) => c.from('no_such_table').select('id');"), [
        'no_such_table: no table or view of that name in the schema',
      ]);
    });

    test('a view the tree creates is taken on trust', () {
      expect(
        problems(
          "f(c) => c.from('my_view').select('anything');",
          sql: [
            'create or replace view public.my_view as select 1 as anything;',
          ],
        ),
        isEmpty,
      );
    });

    test('a constraint is not a column', () {
      expect(
        declaredColumns(
          "id uuid, constraint c check (x > 0), unique (id), name text",
        ),
        {'id', 'name'},
      );
    });
  });
}
