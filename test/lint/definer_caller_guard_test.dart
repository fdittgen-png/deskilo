// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1228, #2588 C1 — a SECURITY DEFINER function a signed-in person can call
// checks who is calling.
//
// Definer means the function runs with the owner's rights and RLS does not
// apply, so the guard is written by hand — and was forgotten three times in
// fifty-seven. The scanner (definer_scan.dart) reads migration text: a
// HEURISTIC, described there, that the real-role database and HTTP checks of
// CI complement and do not replace. Its first version delimited a body with
// `$$;`, so a `$fn$` function borrowed the guard of the next function; the
// fixtures below keep each way it was wrong from coming back.
//
// The functions it still finds are listed in definer_unreviewed.txt, each as
// `name/parameters | status`. Nobody has READ them yet: the list is the work
// to do, not a verdict, and it only shrinks. A new definer function without a
// guard fails here; so does an entry whose function is guarded or gone.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'definer_scan.dart';
import 'lint_sources.dart';

List<MigrationText> _sql(List<String> files) => [
  for (var i = 0; i < files.length; i++) (path: '$i.sql', sql: files[i]),
];

const _wrapped = r'''
create or replace function public.reads(p_workspace_id uuid)
returns jsonb language sql security definer as $fn$
  select to_jsonb(1);
$fn$;
create or replace function public.guarded(p_workspace_id uuid)
returns jsonb language plpgsql security definer as $fn$
begin
  if auth.uid() is null then raise exception 'no'; end if;
  return to_jsonb(1);
end;
$fn$;
''';

/// The conditions of row policies that somebody without a sign-in has to be able to call, each with its reason. They are no reads of the
/// catalogue: each answers yes or no, writes nothing, and says no more than the table whose policy asks it.
const Map<String, String> _policyConditions = {
  'public_card_shown': 'the policy of the public cards asks it, so a business that has moved away shows no card to anybody',
};

/// #2833 (ADR 0055) -- an anonymous public read has no caller to check: anyone may ask it. Only the RPC of an operation
/// the public network catalogue marks both anonymous and a read is exempt; public_network_contract_test pins each such
/// operation as a read executable by anon, and the test below pins that its function writes no table but its own
/// rate-limit table (`<rpc>s`).
Set<String> _anonymousCatalogueReads() {
  final catalogue =
      jsonDecode(File('contracts/public_network/operations.json').readAsStringSync()) as Map<String, dynamic>;
  return {
    for (final op in (catalogue['operations'] as List).cast<Map<String, dynamic>>())
      if (op['principal'] == 'anonymous' &&
          op['mutation'] == 'read' &&
          (op['binding'] as Map)['kind'] == 'rpc')
        (op['binding'] as Map)['rpc'] as String,
  };
}

/// The tables the latest definition of `public.[name]` in [migrations] inserts into, updates or deletes from.
Set<String> _writtenTables(List<MigrationText> migrations, String name) {
  final head = RegExp('create\\s+or\\s+replace\\s+function\\s+public\\.$name\\s*\\(', caseSensitive: false);
  for (final m in migrations.reversed) {
    final at = head.firstMatch(m.sql);
    if (at == null) continue;
    final tag = RegExp(r'as\s+(\$[a-z_]*\$)', caseSensitive: false).firstMatch(m.sql.substring(at.start))!;
    final start = at.start + tag.end;
    final body = m.sql.substring(start, m.sql.indexOf(tag.group(1)!, start));
    return {
      for (final w in RegExp(
        r'\b(?:insert\s+into|update(?!\s+set\b)|delete\s+from)\s+(?:public\.)?([a-z_]+)',
        caseSensitive: false,
      ).allMatches(body.replaceAll(RegExp(r'--[^\n]*'), '')))
        w.group(1)!,
    };
  }
  return const {};
}

void main() {
  test('#2833 an anonymous catalogue read writes nothing but its own rate-limit table', () {
    final migrations = repositoryMigrations(sqlFiles('supabase/migrations'));
    final reads = _anonymousCatalogueReads();
    expect(reads, contains('public_availability_read'));
    for (final rpc in reads) {
      expect(_writtenTables(migrations, rpc).difference({'${rpc}s'}), isEmpty, reason: rpc);
    }
    expect(_writtenTables(migrations, 'public_availability_read'), {'public_availability_reads'});
  });

  test('#2833 the schema guarantee excepts exactly the catalogue\'s anonymous reads', () {
    final sql = File('supabase/tests/database/00_schema_guarantees.sql').readAsStringSync();
    final listed = RegExp(r"p\.proname <> all \(array\[([^\]]*)\]\)").firstMatch(sql);
    expect(listed, isNotNull, reason: '00_schema_guarantees test 3 names the published anonymous reads');
    final names = {for (final m in RegExp("'([a-z_]+)'").allMatches(listed!.group(1)!)) m.group(1)!};
    expect(names, _anonymousCatalogueReads());
    // what the guarantee excepts beside the catalogue is exactly the listed conditions of policies, and none of them writes
    final beside = {for (final m in RegExp(r"p\.proname <> '([a-z_]+)'").allMatches(sql)) m.group(1)!};
    expect(beside, _policyConditions.keys.toSet());
    final migrations = repositoryMigrations(sqlFiles('supabase/migrations'));
    for (final condition in _policyConditions.keys) {
      expect(_writtenTables(migrations, condition), isEmpty, reason: condition);
    }
  });

  group('the scanner', () {
    test('a body ends at its own dollar-quote, not at the next function', () {
      expect(unguardedExposedDefiners(_sql([_wrapped])), ['reads/1']);
    });

    test('a guard named in a comment or a message is not a guard', () {
      const sql = r'''
create or replace function public.f(p_member_id uuid)
returns int language plpgsql security definer as $$
begin
  -- must call has_permission(...) one day
  raise notice 'is_member_of is not checked';
  return 1;
end;
$$;
''';
      expect(unguardedExposedDefiners(_sql([sql])), ['f/1']);
    });

    test('an overload is its own function', () {
      const sql = r'''
create or replace function public.g(p_workspace_id uuid)
returns int language plpgsql security definer as $$
begin perform auth.uid(); return 1; end;
$$;
create or replace function public.g(p_workspace_id uuid, p_other uuid)
returns int language plpgsql security definer as $$
begin return 1; end;
$$;
''';
      expect(unguardedExposedDefiners(_sql([sql])), ['g/2']);
    });

    test('exposure follows grants and revokes in order', () {
      const make = r'''
create or replace function public.h()
returns int language sql security definer as $$ select 1 $$;
''';
      // A new function is executable by authenticated until it is revoked.
      expect(unguardedExposedDefiners(_sql([make])), ['h/0']);
      expect(
        unguardedExposedDefiners(
          _sql([
            make,
            'revoke execute on function public.h() from public, anon, authenticated;',
          ]),
        ),
        isEmpty,
      );
      // Revoking from public and anon alone leaves authenticated's own grant.
      expect(
        unguardedExposedDefiners(
          _sql([
            make,
            'revoke execute on function public.h() from public, anon;',
          ]),
        ),
        ['h/0'],
      );
      expect(
        unguardedExposedDefiners(
          _sql([
            make,
            'revoke execute on function public.h() from authenticated;',
            'grant execute on function public.h() to authenticated;',
          ]),
        ),
        ['h/0'],
      );
    });

    test('a trigger function and an invoker function are out of scope', () {
      const sql = r'''
create or replace function public.t()
returns trigger language plpgsql security definer as $$ begin return new; end; $$;
create or replace function public.i(p_member_id uuid)
returns int language sql as $$ select 1 $$;
''';
      expect(unguardedExposedDefiners(_sql([sql])), isEmpty);
    });

    test(
      'one level of delegation to a guarded function counts, two do not',
      () {
        const sql = r'''
create or replace function public.gate(p_workspace_id uuid)
returns void language plpgsql security definer as $$
begin perform auth.uid(); end;
$$;
create or replace function public.one(p_workspace_id uuid)
returns int language sql security definer as $$ select public.gate(p_workspace_id) is null $$;
create or replace function public.two(p_workspace_id uuid)
returns int language sql security definer as $$ select public.one(p_workspace_id) $$;
''';
        // `two` hands over to `one`, which only hands over to `gate`.
        expect(unguardedExposedDefiners(_sql([sql])), ['two/1']);
      },
    );
  });

  test('every exposed definer function checks its caller, or is listed', () {
    final anonymous = _anonymousCatalogueReads();
    final found = unguardedExposedDefiners(
      repositoryMigrations(sqlFiles('supabase/migrations')),
    ).where((f) => !anonymous.contains(f.split('/').first) && !_policyConditions.containsKey(f.split('/').first)).toList();
    final listed = <String>{
      for (final line in File2.lines('test/lint/definer_unreviewed.txt'))
        if (line.trim().isNotEmpty && !line.trim().startsWith('#'))
          line.split('|').first.trim(),
    };
    expect(
      found.toSet().difference(listed),
      isEmpty,
      reason:
          'these run with the owner\'s rights, are callable by a signed-in '
          'person and never check who is asking, directly or through one '
          'guarded helper. Add the guard (auth.uid(), has_permission, '
          'is_member_of, ...); do not add to definer_unreviewed.txt.',
    );
    expect(
      listed.difference(found.toSet()),
      isEmpty,
      reason:
          'these are guarded, revoked or gone: delete them from '
          'definer_unreviewed.txt (the list only shrinks)',
    );
  });
}
