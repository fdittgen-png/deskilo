// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3731 (K4) — the consumer contract is complete, and every new migration
// says what it does to installed apps.
//
// 1. Every server call in lib/ and packages/ names its function or table in
//    a way tool/consumer_contract.dart can read: a string literal, an
//    operation spec (`rpc:` / `relation:`), a helper whose file spells the
//    name, or a `// consumer-contract: name` comment. Otherwise a release
//    would claim less than it calls, and the database job could not prove it.
// 2. The extractor reads what it says it reads (planted sources; the names an
//    answer is read by: consumer_answers_test.dart). An answer whose reader it
//    does not find stands in contracts/consumer/answers_not_followed.json,
//    which only gets shorter.
// 3. A migration after [_appsLineFrom] carries `-- apps:` beside its risk
//    line (ADR 0053, section 4); one that says `additive` drops and renames
//    nothing.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/consumer_contract.dart';
import '../../tool/consumer_contract/answer_releases.dart';
import '../../tool/consumer_contract/extract.dart';
import '../../tool/migration_apps.dart';
import 'lint_sources.dart';

/// The first migration that must carry the `-- apps:` line: the ones before
/// it are classified by the consumer-contract check, not by a header.
const int _appsLineFrom = 898;

ConsumerContract _of(String source) {
  final c = ConsumerContract();
  extractInto(
    c,
    'planted.dart',
    source,
    server: ServerNames({'helper_fn'}, {'held_table'}),
  );
  return c;
}

/// The functions whose answer the app uses and whose reader the syntax does
/// not show.
const _notFollowed = 'contracts/consumer/answers_not_followed.json';

/// The differences between a release and today's schema that are meant.
const _meant = 'contracts/consumer/answers_meant.json';

void main() {
  /// What this tree calls, and by which names it reads the answers.
  final contract = extractTree(Directory.current.path, answers: true);

  test('every server call in the app names what it calls', () {
    expect(
      contract.unresolved,
      isEmpty,
      reason:
          'name it with a string literal, or put '
          '`// consumer-contract: <name>` on the call or the line above',
    );
    expect(contract.functions, isNotEmpty);
    expect(contract.tables, isNotEmpty);
  });

  test('every answer the app uses is followed to its reader, but for a list that only gets shorter', () {
    final listed = (jsonDecode(File(_notFollowed).readAsStringSync()) as List).cast<String>();
    final open = contract.answers!.notFollowed;
    expect(
      {
        for (final MapEntry(:key, :value) in open.entries)
          if (!listed.contains(key)) key: value,
      },
      isEmpty,
      reason:
          'the names these answers are read by are not seen, so nothing would tell when the server renames one. '
          'Read the answer where it arrives: `X.fromJson(await client.rpc(...))`, or put it in a local variable and '
          'hand that to the reader; give back the object, not the raw answer, and let the class name be the only one '
          'the file imports',
    );
    expect(
      listed.where((f) => !open.containsKey(f)),
      isEmpty,
      reason: 'followed now, or not called any more: take the line out of $_notFollowed',
    );
    expect(listed, [...listed]..sort());
  });

  test('a meant difference says which release, function and path it is about, and why', () {
    for (final line in jsonDecode(File(_meant).readAsStringSync()) as List) {
      // With "difference" it is about a kind of value (consumer_answer_kinds_test.dart), without about a name.
      final keys = [...(line as Map).keys]..remove('difference');
      expect(keys, unorderedEquals(['release', 'function', 'path', 'reason']));
      expect(line['difference'], anyOf(isNull, isIn([for (final d in AnswerDifference.values) d.name])));
      expect((line['reason'] as String).trim(), isNotEmpty, reason: '$line');
    }
  });

  test('a release contract exists and is one the check can read', () {
    final files = filesWithExtension('contracts/consumer/releases', '.json');
    expect(files, isNotEmpty);
    for (final f in files) {
      final j = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
      expect(j['format'], 'deskilo.consumer-contract', reason: f.path);
      expect(j['source'], isA<String>(), reason: f.path);
      expect(j['functions'], isA<Map<String, Object?>>(), reason: f.path);
      expect(j['tables'], isA<Map<String, Object?>>(), reason: f.path);
      expect(
        j.containsKey('unresolved'),
        isFalse,
        reason:
            '${f.path}: every call of the release must be named, '
            'by hand under "declared" when its tag cannot show it',
      );
    }
  });

  group('the extractor', () {
    test('reads a literal call with its parameters', () {
      final c = _of(
        '''f(c) => c.rpc<Object?>('fn_a', params: {'p_x': 1, 'p_y': 2});''',
      );
      expect(c.functions['fn_a']!.callSets, {'p_x,p_y'});
      expect(c.functions['fn_a']!.optional, isFalse);
    });

    test('a call that reads a missing function as an answer is optional', () {
      final c = _of('''
f(c) async {
  try { await c.rpc('fn_b'); } on Object catch (e) { if (isMissingFunction(e)) return; }
}''');
      expect(c.functions['fn_b']!.optional, isTrue);
    });

    test('a helper call is attributed through the names its file spells', () {
      final c = _of('''
class R {
  Future<Object?> _call(String fn, Map<String, Object?> p) => c.rpc(fn, params: p);
  save() => _call('helper_fn', {'p_id': 1});
}''');
      expect(c.unresolved, isEmpty);
      expect(c.functions['helper_fn']!.params, {'p_id'});
    });

    test('a name no syntax and no comment shows is unresolved', () {
      final c = _of('''f(c, n) => c.rpc(n);''');
      expect(c.unresolved, ['planted.dart:1']);
    });

    test('the second argument of a helper is what it sends, a set for something else is not', () {
      final c = _of('''
f(rpc) => rpc('fn_f', {'p_x': 1});
g(rpc, all) => rpc('fn_g', all);
Future<Object?> _months(c, String fn) => c.rpc(fn);
h(c) => _months(c, 'helper_fn', forbidden: const {a, b});''');
      expect(c.functions['fn_f']!.callSets, {'p_x'});
      expect(c.functions['fn_g']!.callSets, isEmpty);
      expect(c.functions['helper_fn']!.callSets, isEmpty);
    });

    test('a comment names what a variable holds', () {
      final c = _of('''
f(c, n) =>
    // consumer-contract: fn_c, fn_d
    c.rpc(n);''');
      expect(c.unresolved, isEmpty);
      expect(c.functions.keys, containsAll(['fn_c', 'fn_d']));
    });

    test('reads the columns a query selects, filters and writes', () {
      final c = _of('''
f(c) => c.from('t').select('a, label:b, d::text, rel(x, y)').eq('e', 1);
g(c) => c.from('t').insert({'w': 1});
h(c) => c.storage.from('bucket').list();''');
      expect(c.tables['t']!.columns, {'a', 'b', 'd', 'e', 'w'});
      expect(c.tables.containsKey('bucket'), isFalse);
    });

    test('each call site keeps its own parameter set', () {
      final c = _of('''
a(c) => c.rpc('fn_e', params: {'p_x': 1});
b(c) => c.rpc('fn_e', params: {'p_x': 1, 'p_y': 2});
d(c) => c.rpc('fn_e');''');
      expect(c.functions['fn_e']!.callSets, {'p_x', 'p_x,p_y', ''});
    });

    test('a select over adjacent strings, a star and an upsert key', () {
      final c = _of('''
f(c) => c.from('t').select('a, b, '
    'c').eq('d', 1);
g(c) => c.from('t').select();
h(c) => c.from('t').upsert({'e': 1}, onConflict: 'k1, k2');''');
      expect(c.tables['t']!.columns, {'a', 'b', 'c', 'd', 'e', 'k1', 'k2'});
    });

    test('a select of everything claims only the table', () {
      expect(selectColumns('*'), isNull);
      expect(selectColumns('id, rel(*)'), {'id'});
    });
  });

  test('every migration from $_appsLineFrom on says what it does to apps', () {
    final problems = <String>[];
    final earlier = <String, List<Map<String, bool>>>{};
    final triggers = <String>{};
    for (final f in sqlFiles('supabase/migrations')) {
      final name = f.uri.pathSegments.last;
      final n = int.tryParse(name.split('_').first);
      final sql = f.readAsStringSync();
      if (n != null && n >= _appsLineFrom) {
        problems.addAll(appsFindings(name, sql, earlier: earlier, triggers: triggers));
      }
      rememberFunctions(earlier, sql, triggers: triggers);
    }
    expect(
      problems,
      isEmpty,
      reason:
          'ADR 0053 section 4: `-- apps: additive`, '
          '`-- apps: needs app at least N`, `-- apps: breaks apps below N` or '
          '`-- apps: breaks <what> from apps below N; floor unchanged`',
    );
  });

  group('the apps line scanner', () {
    const head = '-- SPDX\n-- risk: additive\n';
    List<String> run(String line, String body, [String earlierSql = '']) {
      final earlier = <String, List<Map<String, bool>>>{};
      final triggers = <String>{};
      rememberFunctions(earlier, earlierSql, triggers: triggers);
      return appsFindings(
        '0999_x.sql',
        '$head$line\n$body',
        earlier: earlier,
        triggers: triggers,
      );
    }

    const old = 'create function public.fn_a(p_x int) returns int as \$\$ select 1 \$\$ language sql;';

    test('a file without the line is named', () {
      expect(appsFindings('0999_x.sql', '-- risk: additive\nselect 1;'), hasLength(1));
    });

    test('a comment behind a parameter is not read as the next parameter', () {
      const commented = 'create function public.fn_b(p_x int, -- one, or two\n'
          '  p_y int default 0) returns int as \$\$ select 1 \$\$ language sql;';
      const plain = 'create or replace function public.fn_b(p_x int, p_y int default 0) '
          'returns int as \$\$ select 1 \$\$ language sql;';
      expect(run('-- apps: additive', plain, commented), isEmpty);
      expect(
        run('-- apps: additive', plain.replaceFirst(' default 0', ''), commented),
        hasLength(1),
        reason: 'a default taken away is still seen',
      );
    });

    test('additive passes a new function and a defaulted new parameter', () {
      expect(run('-- apps: additive', 'create table t(a int);'), isEmpty);
      expect(
        run(
          '-- apps: additive',
          'create or replace function public.fn_a(p_x int, p_y int default 0) returns int as \$\$ select 1 \$\$ language sql;',
          old,
        ),
        isEmpty,
      );
    });

    test('additive that drops a table, column or function fails', () {
      for (final d in [
        'drop table t;',
        'alter table t drop column c;',
        'drop function public.fn_a(int);',
        'alter table t rename column a to b;',
      ]) {
        expect(run('-- apps: additive', d), hasLength(1), reason: d);
      }
      expect(run('-- apps: breaks apps below 5', 'drop table t;'), hasLength(1),
          reason: 'breaks needs the floor');
    });

    test('additive may drop a trigger function, which no app can call, and no function that was ever anything else', () {
      const body = 'language plpgsql as \$\$ begin return new; end \$\$;';
      const trigger = 'create function public.fn_t()\nreturns trigger $body';
      const dropped = 'drop function public.fn_t();';
      expect(run('-- apps: additive', dropped, trigger), isEmpty);
      expect(run('-- apps: additive', 'drop function public.fn_a(int);', trigger), hasLength(1));
      const called = 'create function public.fn_t(p_x int) returns int as \$\$ select 1 \$\$ language sql;';
      expect(run('-- apps: additive', dropped, '$trigger\n$called'), hasLength(1));
      expect(run('-- apps: additive', dropped, '$called\n$trigger'), hasLength(1));
    });

    test('additive that drops a parameter or adds one without default fails', () {
      final dropped = run(
        '-- apps: additive',
        'create or replace function public.fn_a() returns int as \$\$ select 1 \$\$ language sql;',
        old,
      );
      expect(dropped.single, contains('fn_a'));
      final added = run(
        '-- apps: additive',
        'create or replace function public.fn_a(p_x int, p_y int) returns int as \$\$ select 1 \$\$ language sql;',
        old,
      );
      expect(added.single, contains('fn_a(p_x, p_y)'));
    });

    test('additive may drop and recreate a function to add a defaulted '
        'parameter, and only then', () {
      const recreate =
          'drop function if exists public.fn_a(int);\n'
          'create function public.fn_a(p_x int, p_y int default 0) returns int as \$\$ select 1 \$\$ language sql;';
      expect(run('-- apps: additive', recreate, old), isEmpty);
      const recreateNarrower =
          'drop function if exists public.fn_a(int);\n'
          'create function public.fn_a() returns int as \$\$ select 1 \$\$ language sql;';
      expect(
        run('-- apps: additive', recreateNarrower, old).single,
        contains('fn_a'),
      );
      const dropsAnother =
          'drop function if exists public.fn_b(int);\n'
          'create function public.fn_a(p_x int, p_y int default 0) returns int as \$\$ select 1 \$\$ language sql;';
      expect(
        run('-- apps: additive', dropsAnother, old).single,
        contains('drops or renames'),
      );
    });

    test('additive may rename a function away that it creates again under its name', () {
      const renamed = 'alter function public.fn_a(int) rename to fn_a_inner;\n';
      const again = 'create function public.fn_a(p_x int) returns int as \$\$ select 1 \$\$ language sql;';
      expect(run('-- apps: additive', '$renamed$again', old), isEmpty);
      expect(run('-- apps: additive', renamed, old).single, contains('drops or renames'));
    });

    test('additive may write a function again from its own text with a defaulted parameter, and only then', () {
      const helper = 'do \$h\$ begin v_def := pg_get_functiondef(p_function);\n'
          "  if p_drop then execute 'drop function ' || p_function; end if;\n"
          '  execute v_def; end \$h\$;\n';
      String call(String after) => "select pg_temp.rewrite('public.fn_a(integer)', array[\n"
          '  [\$o\$p_x integer)\$o\$, \$n\$$after)\$n\$],\n'
          '  [\$o\$select 1\$o\$, \$n\$select 2\$n\$]], true);';
      expect(run('-- apps: additive', helper + call('p_x integer, p_y uuid DEFAULT NULL::uuid')), isEmpty);
      expect(run('-- apps: additive', helper + call('p_x integer, p_y uuid')).single, contains('fn_a'));
      expect(run('-- apps: additive', helper + call('p_y uuid DEFAULT NULL::uuid')).single, contains('fn_a'));
      expect(
        run('-- apps: additive', "do \$h\$ begin execute 'drop function ' || v_name; end \$h\$;").single,
        contains('drops or renames'),
        reason: 'dropped and not written again',
      );
    });

    test('additive that removes a default an old call omits fails', () {
      const defaulted =
          'create function public.fn_a(p_x int default 1) returns int as \$\$ select 1 \$\$ language sql;';
      expect(
        run(
          '-- apps: additive',
          'create or replace function public.fn_a(p_x int) returns int as \$\$ select 1 \$\$ language sql;',
          defaulted,
        ).single,
        contains('fn_a(p_x)'),
      );
    });

    test('a comment that mentions drop table does not count', () {
      expect(run('-- apps: additive', '-- drop table t;\nselect 1;'), isEmpty);
    });

    test('breaks below N must raise the floor to N in the same file', () {
      expect(run('-- apps: breaks apps below 5', 'select 1;').single,
          contains('deskilo_app_floor'));
      const raise =
          'create or replace function public.deskilo_app_floor() returns int language sql as \$\$ select 5::int; \$\$;';
      expect(run('-- apps: breaks apps below 5', raise), isEmpty);
      expect(run('-- apps: breaks apps below 6', raise), hasLength(1));
    });

    test('a narrowed break names what it breaks, says the floor is unchanged and does not raise it (#4573)', () {
      const line = '-- apps: breaks age-restricted till lines from apps below 1053; floor unchanged';
      expect(run(line, 'select 1;'), isEmpty);
      expect(run('-- apps: breaks age-restricted till lines from apps below 1053', 'select 1;').single,
          contains('no `-- apps:` line'), reason: 'without "floor unchanged" it is no apps line at all');
      const raise =
          'create or replace function public.deskilo_app_floor() returns int language sql as \$\$ select 1053::int; \$\$;';
      expect(run(line, raise).single, contains('raises deskilo_app_floor'));
    });

    test('needs app at least N asks nothing of the floor', () {
      expect(run('-- apps: needs app at least 3', 'select 1;'), isEmpty);
    });
  });
}
