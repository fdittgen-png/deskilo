// SPDX-License-Identifier: AGPL-3.0-or-later
//
// tool/contract_predict.dart — a migration that defines its routines WHOLE
// can carry its contract digest on the first push; an anchored patch is
// refused (its digest still comes from the CI artifact). The splice
// reproduces the committed contract byte for byte, so it can only change
// the entries the migration owns.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/contract_predict/predict.dart';

void main() {
  final contract = File('assets/instance/contract.txt').readAsStringSync();
  String migration(String prefix) =>
      Directory('supabase/migrations')
          .listSync()
          .whereType<File>()
          .firstWhere((f) => f.uri.pathSegments.last.startsWith(prefix))
          .readAsStringSync();

  test('a whole-function migration is fully predictable', () {
    final s = scan(migration('0330_'));
    expect(s.routines, {'open_payment_intent'});
    expect(s.unsafe, isEmpty);
    expect(scan(migration('0332_')).routines, {'plan_media_orphans'});
  });

  test('an anchored patch is refused, a commented name is not code', () {
    final s = scan('''
-- create or replace function public.ghost(
do \$\$ begin
  select pg_get_functiondef(p.oid) into v from pg_proc p where proname = 'calendar_items';
end \$\$;
create or replace function public.fresh(p int) returns int language sql as \$f\$ select p \$f\$;
''');
    expect(s.routines, {'fresh'});
    expect(s.unsafe, ['routine calendar_items is patched by anchor']);
  });

  test('a new constraint on an existing table is refused; a new table is '
      'owned with its constraints and triggers', () {
    final s = scan('''
create table public.things (id uuid primary key);
alter table public.things add constraint things_x check (true);
alter table public.reservations add constraint r_y check (true);
''');
    expect(s.tables, {'things'});
    expect(s.unsafe, ['constraints of existing table reservations change']);
  });

  test('the query is the contract query, narrowed to the owned entries', () {
    final sql = predictionSql(
      Process.runSync('bash', [
        'scripts/contract_check.sh',
        '--print-sql',
      ]).stdout as String,
      scan(migration('0330_')),
    );
    expect(sql, contains('json_agg(line order by line collate "C")'));
    expect(sql, contains("'routine public.open_payment_intent(%'"));
    expect(sql, contains('body:'));
  });

  test('splicing the entries already there reproduces the contract', () {
    final scope = scan(migration('0330_'));
    final mine = [
      for (final l in contract.split('\n'))
        if (l.startsWith('routine public.open_payment_intent(')) l,
    ];
    expect(mine, hasLength(1));
    expect(splice(contract, scope, mine), contract);
    // Dropped from the file and spliced back: the same file again.
    final without = contract.replaceFirst('${mine.single}\n', '');
    expect(splice(without, scope, mine), contract);
  });

  test('multi-line constraint entries keep their place', () {
    final scope = MigrationScope({'zzz_new'}, {}, []);
    final out = splice(contract, scope, ['routine public.zzz_new() -> void']);
    expect(
      out.replaceFirst('routine public.zzz_new() -> void\n', ''),
      contract,
    );
  });

  test('the pasted MCP row and a bare array both parse', () {
    expect(parseEntries('[{"lines": ["a", "b"]}]'), ['a', 'b']);
    expect(parseEntries('["a"]'), ['a']);
    expect(parseEntries('[{"lines": null}]'), isEmpty);
  });

  test('a patch loop that names its routines in data is refused too', () {
    final s = scan(r'''
do $m$ begin
  for v in select * from (values ('mcp_execute_v1', 'x')) t(fn, a) loop
    select pg_get_functiondef(p.oid) into d from pg_proc p where p.proname = v.fn;
  end loop;
end $m$;
''');
    expect(s.unsafe, ['a routine is patched by anchor (names not parsed)']);
  });

  // #4563 -- the lane's one prediction step reads, in the same rolled-back
  // transaction, what a patch or an alter leaves: those routines and tables
  // are owned too, and only a patch loop naming its routines in data is not.
  test('complete: an anchored patch and an alter function are owned', () {
    final s = scan(r'''
do $p$ begin
  v := pg_get_functiondef('public.event_type_view_permissions(text)'::regprocedure);
  select pg_get_functiondef(p.oid) into w from pg_proc p where proname = 'calendar_items';
end $p$;
alter function public.template_walk_payload(jsonb, jsonb) stable;
''', complete: true);
    expect(s.routines, {
      'event_type_view_permissions',
      'calendar_items',
      'template_walk_payload',
    });
    expect(s.unsafe, isEmpty);
  });

  test('complete: an existing table whose constraints or triggers change is '
      'owned whole', () {
    final s = scan('''
alter table public.reservations add constraint r_y check (true);
create trigger links_tell after insert on public.billing_party_links
  for each row execute function public.f();
''', complete: true);
    expect(s.tables, {'reservations', 'billing_party_links'});
    expect(s.unsafe, isEmpty);
  });

  test('complete: a patch loop that names its routines in data stays '
      'unpredicted', () {
    final s = scan(r'''
do $m$ begin
  v := pg_get_functiondef('public.named_one(text)'::regprocedure);
  for v in select * from (values ('mcp_execute_v1', 'x')) t(fn, a) loop
    select pg_get_functiondef(p.oid) into d from pg_proc p where p.proname = v.fn;
  end loop;
end $m$;
''', complete: true);
    expect(s.routines, contains('named_one'));
    expect(s.unsafe, ['a routine is patched by anchor (names not parsed)']);
  });

  test('without complete, an alter function is still refused, as before', () {
    expect(
      scan('alter function public.template_walk_payload(jsonb, jsonb) stable;')
          .unsafe,
      ['routine template_walk_payload is patched by anchor'],
    );
  });

  test('complete: the scopes of 1043 to 1048 as one, spliced with the lines '
      'already there, reproduce the contract byte for byte', () {
    final scope = union([
      for (final n in ['1043_', '1044_', '1045_', '1046_', '1047_', '1048_'])
        scan(migration(n), complete: true),
    ]);
    expect(scope.routines, containsAll(['void_invoice', 'template_walk_payload']));
    final owned = [
      for (final e in contract.split('\n'))
        if (scope.routines.any((r) => e.startsWith('routine public.$r(')) ||
            scope.tables.any(
              (t) => e.startsWith('constraint $t.') || e.startsWith('trigger $t.'),
            ))
          e,
    ];
    expect(owned, isNotEmpty);
    expect(splice(contract, scope, owned), contract);
  });

  test('an entry is named by its routine signature, or its table and name', () {
    expect(
      entryKey('routine public.f(p int) -> int | function | invoker | volatile | exec:- | body:abc'),
      'routine public.f(p int)',
    );
    expect(
      entryKey("constraint events.events_type_check CHECK ((type = 'x'::text))"),
      'constraint events.events_type_check',
    );
    expect(entryKey('trigger t.tr CREATE TRIGGER tr AFTER INSERT ON public.t'), 'trigger t.tr');
  });

  test('what changed before and after is owned, however it was changed: a '
      'rewritten constraint is replaced, a dropped one removed', () {
    const before = '# header\n'
        "constraint events.events_type_check CHECK ((type = 'a'::text))\n"
        'constraint gone.gone_check CHECK (true)\n'
        'routine public.keep() -> int | function | invoker | volatile | exec:- | body:111\n';
    final changed = changedEntries(
      ["constraint events.events_type_check CHECK ((type = 'b'::text) OR (type = 'a'::text))"],
      [
        "constraint events.events_type_check CHECK ((type = 'a'::text))",
        'constraint gone.gone_check CHECK (true)',
      ],
    );
    final after = splice(
      before,
      MigrationScope({}, {}, []),
      changed.added,
      keys: changed.keys,
    );
    expect(after, '# header\n'
        "constraint events.events_type_check CHECK ((type = 'b'::text) OR (type = 'a'::text))\n"
        'routine public.keep() -> int | function | invoker | volatile | exec:- | body:111\n');
  });
}
