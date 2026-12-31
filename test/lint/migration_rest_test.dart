// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A migration that writes rows of a business writes them while a business rests too. Every table of a business refuses a write at
// rest, so an update of all rows would be refused as a whole on a server where one business is on its way to another. The migration
// says `rest_lets_migration()` before such a statement and `rest_lets_nobody()` right after it, or names the reason why it may be
// refused in a comment of that statement: `-- rest: <reason>`.
//
// The rule reads what the file itself runs, `do` blocks and the text of an `execute` included. It does not see what a function writes
// that the file calls, nor a text that is put together in a variable first.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';
import 'rest_writes.dart';

/// The statement that makes the function: the rule holds from the migration that carries it.
const _begins = 'create function public.rest_lets_migration()';

void main() {
  final guarded = tablesWithRestGuards(File('assets/instance/contract.txt').readAsStringSync());

  test('the tables with a guard come from the contract of the database', () {
    expect(guarded.length, greaterThan(400));
    expect(guarded, containsAll(<String>['workspaces', 'members', 'session_entitlements']));
    expect(guarded, isNot(contains('profiles')), reason: 'it belongs to a person');
  });

  test('a migration that writes rows of a business writes them at rest too', () {
    final files = sqlFiles('supabase/migrations');
    final first = files.indexWhere((f) => f.readAsStringSync().contains(_begins));
    expect(first, isNonNegative, reason: 'the migration with the function is found');
    expect(
      {
        for (final file in files.skip(first))
          if (restProblems(file.readAsStringSync(), guarded) case final found when found.isNotEmpty) file.uri.pathSegments.last: found,
      },
      isEmpty,
      reason: 'put "select public.rest_lets_migration();" before the statement and "select public.rest_lets_nobody();" right after it '
          '(perform inside a do block), or say in a comment of the statement why it may be refused: "-- rest: <reason>"',
    );
  });

  group('the rule', () {
    /// The verdict on [sql] with two tables that have a guard.
    List<String> verdict(String sql) => restProblems(sql, {'workspaces', 'members'});

    test('names a statement that writes without the call', () {
      expect(verdict('update public.workspaces set name = name;'), [contains('line 1: workspaces')]);
      expect(verdict('\ninsert into members (id) select 1;'), [contains('line 2: members')]);
      expect(verdict('delete from only "public"."members" where true;'), [contains('members')]);
      expect(verdict('MERGE INTO public.members m using x on true when matched then delete;'), [contains('members')]);
      expect(verdict('with gone as (delete from public.members returning id) select count(*) from gone;'), [contains('members')]);
    });

    test('accepts it between the two calls, one statement or more', () {
      expect(
        verdict('''
select public.rest_lets_migration();
update public.workspaces set name = name;
insert into public.members (id) select 1;
select public.rest_lets_nobody();
'''),
        isEmpty,
      );
    });

    test('names a write after the second call', () {
      expect(
        verdict('''
select public.rest_lets_migration();
update public.workspaces set name = name;
select public.rest_lets_nobody();
update public.members set id = id;
'''),
        [contains('line 4: members')],
      );
    });

    test('names a first call without the second, with a write or without', () {
      expect(verdict('select public.rest_lets_migration();\nupdate public.workspaces set name = name;'), [contains('line 1: rest_lets_nobody()')]);
      expect(verdict('select public.rest_lets_migration();'), [contains('line 1: rest_lets_nobody()')]);
    });

    test('a call in the same statement comes too late', () {
      expect(verdict('with a as (select public.rest_lets_migration()) update public.members set id = 1; select public.rest_lets_nobody();'),
          [contains('members')]);
    });

    test('reads a do block, and a text it executes', () {
      expect(verdict(r'do $x$ begin update public.members set id = 1; end $x$;'), [contains('members')]);
      expect(verdict(r"do $x$ begin execute 'update public.members set id = 1'; end $x$;"), [contains('members')]);
      expect(verdict(r'do $x$ begin execute $q$delete from public.members$q$; end $x$;'), [contains('members')]);
      expect(
        verdict(r'''
do $x$
declare n int;
begin
  perform public.rest_lets_migration();
  update public.members set id = 1;
  get diagnostics n = row_count;
  perform public.rest_lets_nobody();
  raise notice 'rows: %', n;
end $x$;
'''),
        isEmpty,
      );
    });

    test('a table that is put in while it runs needs the call or the reason', () {
      const loop = r"do $x$ declare t text; begin execute format('update public.%I set a = 1', t); end $x$;";
      const joined = r"do $x$ declare t text; begin execute 'delete from public.' || t; end $x$;";
      expect(verdict(loop), [contains('a table named only while it runs')]);
      expect(verdict(joined), [contains('a table named only while it runs')]);
      expect(verdict('select public.rest_lets_migration();\n$loop\nselect public.rest_lets_nobody();'), isEmpty);
    });

    test('a reason in a comment of the statement is enough, for that statement', () {
      expect(verdict('-- rest: only rows of this server\nupdate public.members set id = 1;'), isEmpty);
      expect(verdict('update public.members set id = 1 -- rest: only rows of this server\n;'), isEmpty);
      expect(verdict(r'''
do $x$ begin
  -- rest: only rows of this server
  update public.members set id = 1;
end $x$;
'''), isEmpty);
      expect(
        verdict('''
-- rest: only rows of this server
update public.members set id = 1;
update public.workspaces set name = name;
'''),
        [contains('line 3: workspaces')],
      );
      expect(verdict('update public.members set id = 1; -- rest: for the line it stands on\nupdate public.members set id = 2;'), hasLength(2),
          reason: 'the comment stands after its statement and before no other');
    });

    test('no reason: an empty one, and one that is a text', () {
      expect(verdict('-- rest:\nupdate public.members set id = 1;'), hasLength(1));
      expect(verdict("update public.members set name = '-- rest: x';"), hasLength(1));
    });

    test('emptying a table is refused with the calls too, so it needs the reason', () {
      expect(verdict('select public.rest_lets_migration(); truncate table public.x, public.members; select public.rest_lets_nobody();'),
          [contains('members: a business at rest lets no table be emptied')]);
      expect(verdict('-- rest: no server has a row in it\ntruncate public.members;'), isEmpty);
    });

    test('nobody writes the setting by hand', () {
      expect(verdict("select set_config('deskilo.rest_lets', 'x', true);"), [contains('by hand')]);
      expect(verdict("set local deskilo.rest_lets = 'x';"), [contains('by hand')]);
    });

    test('a function, a comment, a text, a trigger, a policy and another table are no such write', () {
      expect(
        verdict(r'''
-- update public.members set id = 1;
/* update public.members /* twice */ set id = 1; */
create or replace function public.f() returns void language sql as $fn$ update public.members set id = 1; $fn$;
create function pg_temp.g() returns void language plpgsql as $fn$ begin delete from public.members; end $fn$;
create trigger t before insert or update on public.members for each row execute function public.f();
create policy p on public.members for update to authenticated using (true);
grant insert, update, delete on public.members to authenticated;
comment on table public.members is 'the owner''s update public.members';
select id from public.members for update;
insert into public.event_type_entries (event_type) values ('x') on conflict (event_type) do update set event_type = excluded.event_type;
update public.members_archive set id = 1;
select pg_temp.patch('public.f()', array[[$a$update public.members$a$, $a$delete from public.members$a$]]);
do $p$ begin execute pg_temp.anchor_replace('x', $a$update public.members$a$, $a$delete from public.members$a$); end $p$;
'''),
        isEmpty,
      );
    });
  });
}
