// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Three classes of defect that reviews found again and again in migrations,
// caught here without a review. Every rule looks forward: a migration up to
// [_firstChecked - 1] is applied and never rewritten, so it is grandfathered
// by its number, as in migration_grants_test.
//
//  (a) TIME   a business date is the workspace's day (`workspace_today`), never
//             the server's: no `current_date` and no `now()::date`.
//  (b) RESTATE a full `create or replace function` of a function an earlier
//             migration defines says `-- restates NNNN` directly above it, and
//             NNNN is the LATEST earlier migration that defines it, so the
//             author diffed against the live body and not an old copy.
//      From 1048 on (#4397 part 4) a restatement of a function whose new body is longer than 80 lines also says how
//             much it changes: `-- restates NNNN: K of N lines change`, K the lines of the function's snapshot
//             (supabase/schema/functions/<name>.sql) the branch adds over the merge base with origin/master, N the
//             lines of the new body. A whole restatement that changes three lines of four hundred says so in review.
//             K is stated once and not compared again: what it counts against moves when another migration lands or a
//             batch reaches master, and three green migrations went red that way without a change of their own.
//  (c) AUDIENCE a column added to a table adds its audience in the same file:
//             a column grant or revoke naming it, or the comment
//             `-- audience: all row readers`.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/migration_share/share.dart';
import 'lint_sources.dart';

/// The first migration the rules apply to; earlier ones are grandfathered
/// (0860 was written before the rules existed and adds two columns with no
/// stated audience).
const String _firstChecked = '0861';

final _lineComment = RegExp(r'--[^\n]*');

String _code(String sql) => sql.replaceAll(_lineComment, '');

final _today = RegExp(r'\bcurrent_date\b|now\(\)\s*::\s*date', caseSensitive: false);

/// The text a patch looks for in a live function (`$o$…$o$`): what it takes away, not what the migration runs.
final _oldText = RegExp(r'\$o\$.*?\$o\$', dotAll: true);

/// The server-clock dates [sql] reads, comments and the old text of a patch left out.
List<String> serverDates(String sql) =>
    [for (final m in _today.allMatches(_code(sql).replaceAll(_oldText, ''))) m.group(0)!];

final _create = RegExp(
  r'create\s+or\s+replace\s+function\s+public\.([a-z0-9_]+)',
  caseSensitive: false,
);

final _restates = RegExp(r'--\s*restates\s+(\d{4})\b');

/// For each `create or replace function public.f` in [sql] that [latest] says an
/// earlier migration defines: the number its comment must name, or a message
/// when the comment is missing or names another one.
List<String> restateFaults(String sql, Map<String, String> latest) {
  final faults = <String>[];
  for (final m in _create.allMatches(sql)) {
    final fn = m.group(1)!.toLowerCase();
    final want = latest[fn];
    if (want == null) continue;
    final above = sql.substring(0, m.start).split('\n');
    final near = above.reversed.take(4).join('\n');
    final said = _restates.allMatches(near).map((x) => x.group(1)).toList();
    if (said.isEmpty) {
      faults.add('$fn: add `-- restates $want` above it');
    } else if (!said.contains(want)) {
      faults.add('$fn: says restates ${said.last}, the latest definition is $want');
    }
  }
  return faults;
}

final _addColumn = RegExp(
  r'alter\s+table\s+(?:if\s+exists\s+)?(?:only\s+)?([a-z0-9_.]+)\s+add\s+column\s+(?:if\s+not\s+exists\s+)?([a-z0-9_]+)',
  caseSensitive: false,
);

/// The columns [sql] adds with no stated audience.
List<String> unstatedAudiences(String sql) {
  final code = _code(sql);
  if (RegExp(r'--\s*audience:\s*all row readers').hasMatch(sql)) return const [];
  return [
    for (final m in _addColumn.allMatches(code))
      if (!RegExp(
        '(grant|revoke)\\s+select\\s*\\([^)]*\\b${m.group(2)}\\b[^)]*\\)',
        caseSensitive: false,
      ).hasMatch(code))
        '${m.group(1)}.${m.group(2)}',
  ];
}

/// git's answer, or null where there is no git or no such revision.
String? _git(List<String> args) {
  try {
    final r = Process.runSync('git', args);
    return r.exitCode == 0 ? (r.stdout as String).trim() : null;
  } on ProcessException {
    return null;
  }
}

void main() {
  final files = sqlFiles('supabase/migrations')
    ..sort((a, b) => a.path.compareTo(b.path));
  String nameOf(File f) => f.uri.pathSegments.last;

  test('a new migration reads no server date (TIME)', () {
    final offenders = [
      for (final f in files)
        if (nameOf(f).compareTo(_firstChecked) >= 0)
          for (final d in serverDates(f.readAsStringSync())) '${nameOf(f)}: $d',
    ];
    expect(offenders, isEmpty,
        reason: 'A business date is the workspace day: use public.workspace_today(ws), '
            'never current_date or now()::date.');
  });

  test('a restated function names the latest migration that defines it (RESTATE)', () {
    final latest = <String, String>{};
    final offenders = <String>[];
    for (final f in files) {
      final sql = f.readAsStringSync();
      final number = nameOf(f).substring(0, 4);
      if (nameOf(f).compareTo(_firstChecked) >= 0) {
        for (final fault in restateFaults(sql, latest)) {
          offenders.add('${nameOf(f)}: $fault');
        }
      }
      for (final fn in definedFunctions(sql)) {
        latest[fn] = number;
      }
    }
    expect(offenders, isEmpty,
        reason: 'Diff the restatement against the latest definition and say so.');
  });

  test('a long restatement in a new migration says how many of its lines change (#4397 part 4)', () {
    final base = _git(['merge-base', 'HEAD', 'origin/master']);
    if (base == null) {
      markTestSkipped('no merge base with origin/master (a shallow or detached checkout): nothing to compare');
      return;
    }
    // the newest earlier definition of each function: a restatement earlier in the branch, else the snapshot at the base
    // (tool/migration_share/share.dart, the counting tool/migration_predict.sh prints too)
    final faults = [
      for (final c in branchShares(
        [for (final f in files) (name: nameOf(f), sql: f.readAsStringSync())],
        onMaster: (name) => _git(['cat-file', '-e', '$base:supabase/migrations/$name']) != null,
        snapshotAtBase: (fn) => _git(['show', '$base:supabase/schema/functions/$fn.sql'])?.split('\n').skip(2).join('\n'),
      ))
        if (c.fault != null) '${c.migration}: ${c.fault}',
    ];
    expect(faults, isEmpty,
        reason: 'put `-- restates NNNN: K of N lines change` above each long restatement, NNNN the newest earlier whole '
            'definition and K the body lines changed against it (dart run tool/migration_share.dart, and '
            'tool/migration_predict.sh, print the exact line, number included).');
  });

  test('a column a migration adds states its audience (AUDIENCE)', () {
    final offenders = [
      for (final f in files)
        if (nameOf(f).compareTo(_firstChecked) >= 0)
          for (final c in unstatedAudiences(f.readAsStringSync())) '${nameOf(f)}: $c',
    ];
    expect(offenders, isEmpty,
        reason: 'Add a column grant or revoke naming the column, or the comment '
            '`-- audience: all row readers`, in the same migration.');
  });

  group('the guards can fail', () {
    test('TIME', () {
      expect(serverDates('select current_date;'), isNotEmpty);
      expect(serverDates('select now()::date;'), isNotEmpty);
      expect(serverDates('-- current_date is wrong\nselect 1;'), isEmpty);
      // a patch that takes a server date away is no reader of one; one that puts it in is
      expect(serverDates(r"f(d, $o$x <= current_date$o$, $n$x <= v_day$n$);"), isEmpty);
      expect(serverDates(r"f(d, $o$x <= v_day$o$, $n$x <= current_date$n$);"), isNotEmpty);
    });
    test('SHARE', () {
      final body = [for (var i = 0; i < 88; i++) '  select $i;'].join('\n');
      String fn(String b) => 'CREATE OR REPLACE FUNCTION public.f(a integer)\n RETURNS void\n LANGUAGE sql\nAS \$function\$\n$b\n\$function\$';
      final old = fn(body);
      final one = fn(body.replaceFirst('select 3;', 'select 33;'));
      final lines = one.split('\n').length;
      expect(changedLines(old, one), 1);
      expect(shareFault('-- restates 1040: 1 of $lines lines change\n$one;', 'f', old), isNull);
      expect(shareFault('-- restates 1040: 1 of ${lines + 1} lines change\n$one;', 'f', old), contains('its body has $lines lines'));
      expect(shareFault('-- restates 1040: 2 of $lines lines change\n$one;', 'f', old), isNull,
          reason: 'another migration may have patched the function since: the count is the author\'s, not a gate');
      expect(shareFault('-- restates 1040\n$one;', 'f', old), contains('say `-- restates NNNN: 1 of $lines lines change`'));
      // a second restatement in the branch counts against the first one, not against the base
      final two = fn(body.replaceFirst('select 3;', 'select 33;').replaceFirst('select 4;', 'select 44;'));
      expect(shareWanted('$two;', 'f', one), '1 of $lines lines change',
          reason: 'two lines differ from the base, one from the newest earlier definition');
      expect(shareWanted('$two;', 'f', old), '2 of $lines lines change');
      final short = fn([for (var i = 0; i < 70; i++) '  select $i;'].join('\n'));
      expect(shareFault('$short;', 'f', old), isNull, reason: '80 lines or fewer: exempt');
    });

    test('SHARE counts bodies: a migration and its snapshot as the earlier definition give one share (#4573)', () {
      final body = [for (var i = 0; i < 88; i++) '  select $i;'].join('\n');
      final asMigration = 'create or replace function public.f(a integer)\nreturns void language sql as \$fn\$\n$body\n\$fn\$';
      final asSnapshot = 'CREATE OR REPLACE FUNCTION public.f(a integer)\n RETURNS void\n LANGUAGE sql\nAS \$function\$\n$body\n\$function\$';
      final next = 'create or replace function public.f(a integer)\nreturns void language sql as \$fn\$\n'
          '${body.replaceFirst('select 3;', 'select 33;')}\n\$fn\$';
      final lines = next.split('\n').length;
      expect(shareWanted('$next;', 'f', asMigration), '1 of $lines lines change');
      expect(shareWanted('$next;', 'f', asSnapshot), '1 of $lines lines change',
          reason: 'the snapshot\'s pg_get_functiondef header is form, not a change');
    });

    test('SHARE names the newest whole definition, never a later anchored patch (#4573)', () {
      final body = [for (var i = 0; i < 88; i++) '  select $i;'].join('\n');
      String def(String b) => 'create or replace function public.f(a integer)\nreturns void language sql as \$fn\$\n$b\n\$fn\$;';
      final checks = branchShares(
        [
          (name: '0973_whole.sql', sql: def(body)),
          (name: '1025_patch.sql', sql: "select pg_get_functiondef('public.f(integer)'::regprocedure);"),
          (name: '1053_restates.sql', sql: def(body.replaceFirst('select 3;', 'select 33;'))),
        ],
        onMaster: (name) => name != '1053_restates.sql',
        snapshotAtBase: (_) => def(body),
      );
      expect([for (final c in checks) (c.migration, c.restates)], [('1053_restates.sql', '0973')]);
      expect(checks.single.fault, contains('say `-- restates 0973: '), reason: 'the line is pasted as printed');
    });

    test('RESTATE', () {
      const sql = 'create or replace function public.f() returns int as \$\$ select 1 \$\$;';
      expect(restateFaults(sql, {'f': '0100'}), isNotEmpty);
      expect(restateFaults('-- restates 0100\n$sql', {'f': '0100'}), isEmpty);
      expect(restateFaults('-- restates 0090\n$sql', {'f': '0100'}), isNotEmpty);
      expect(restateFaults(sql, {}), isEmpty);
    });
    test('AUDIENCE', () {
      const add = 'alter table public.t add column c int;';
      expect(unstatedAudiences(add), ['public.t.c']);
      expect(unstatedAudiences('$add\n-- audience: all row readers'), isEmpty);
      expect(unstatedAudiences('$add\nrevoke select (c) on public.t from authenticated;'), isEmpty);
    });
  });
}
