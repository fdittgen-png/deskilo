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
//  (c) AUDIENCE a column added to a table adds its audience in the same file:
//             a column grant or revoke naming it, or the comment
//             `-- audience: all row readers`.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meta/meta.dart';

import 'lint_sources.dart';

/// The first migration the rules apply to; earlier ones are grandfathered
/// (0860 was written before the rules existed and adds two columns with no
/// stated audience).
const String _firstChecked = '0861';

final _lineComment = RegExp(r'--[^\n]*');

String _code(String sql) => sql.replaceAll(_lineComment, '');

final _today = RegExp(r'\bcurrent_date\b|now\(\)\s*::\s*date', caseSensitive: false);

/// The server-clock dates [sql] reads, comments left out.
List<String> serverDates(String sql) =>
    [for (final m in _today.allMatches(_code(sql))) m.group(0)!];

final _create = RegExp(
  r'create\s+or\s+replace\s+function\s+public\.([a-z0-9_]+)',
  caseSensitive: false,
);

final _restates = RegExp(r'--\s*restates\s+(\d{4})\b');

/// The public functions [sql] creates, in order.
List<String> definedFunctions(String sql) =>
    [for (final m in _create.allMatches(_code(sql))) m.group(1)!.toLowerCase()];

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

/// #4397 part 4 -- the first migration whose long restatements state their share of changed lines.
const String _shareFrom = '1048';

/// A body longer than this states its share.
const int _shareOver = 80;

final _restatesShare = RegExp(r'--\s*restates\s+(\d{4}):\s*(\d+)\s+of\s+(\d+)\s+lines?\s+changes?');

/// The whole definition of public.[fn] in [sql] -- from `create or replace function` to the end of its body -- or null.
@visibleForTesting
String? definitionOf(String sql, String fn) {
  final m = RegExp('create\\s+or\\s+replace\\s+function\\s+public\\.$fn\\s*\\(', caseSensitive: false).firstMatch(sql);
  if (m == null) return null;
  final open = RegExp(r'\bas\s+(\$[A-Za-z_]*\$)', caseSensitive: false).firstMatch(sql.substring(m.start));
  if (open == null) return null;
  final tag = open.group(1)!;
  final bodyStart = m.start + open.end;
  final close = sql.indexOf(tag, bodyStart);
  return close < 0 ? null : sql.substring(m.start, close + tag.length);
}

/// The lines of [next] that are not in [previous] (a longest common subsequence of the lines, trailing blanks ignored).
@visibleForTesting
int changedLines(String previous, String next) {
  List<String> linesOf(String s) => [for (final l in s.split('\n')) l.trimRight()];
  final a = linesOf(previous), b = linesOf(next);
  var row = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0);
    for (var j = 1; j <= b.length; j++) {
      cur[j] = a[i - 1] == b[j - 1] ? row[j - 1] + 1 : (row[j] > cur[j - 1] ? row[j] : cur[j - 1]);
    }
    row = cur;
  }
  return b.length - row[b.length];
}

/// What the restatement of [fn] in [sql] must say, given the newest earlier definition [previous] (the latest earlier
/// migration of the branch that restates it, else its snapshot at the merge base): a message when its body is longer than
/// [_shareOver] lines and the share line is missing or wrong, else null.
@visibleForTesting
String? shareFault(String sql, String fn, String previous) {
  final next = definitionOf(sql, fn);
  if (next == null) return null;
  final lines = next.split('\n').length;
  if (lines <= _shareOver) return null;
  final added = changedLines(previous, next);
  final m = RegExp('create\\s+or\\s+replace\\s+function\\s+public\\.$fn\\s*\\(', caseSensitive: false).firstMatch(sql)!;
  final near = sql.substring(0, m.start).split('\n').reversed.take(4).join('\n');
  final said = _restatesShare.firstMatch(near);
  final want = '$added of $lines lines change';
  if (said == null) return '$fn: say `-- restates NNNN: $want` ($lines lines restated whole)';
  if (int.parse(said.group(2)!) != added || int.parse(said.group(3)!) != lines) {
    return '$fn: says ${said.group(2)} of ${said.group(3)}, the newest earlier definition gives $want';
  }
  return null;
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
    final previous = <String, String>{};
    final faults = <String>[];
    for (final f in files) {
      final name = nameOf(f);
      if (name.compareTo(_shareFrom) < 0) continue;
      if (_git(['cat-file', '-e', '$base:supabase/migrations/$name']) != null) continue; // on master already
      final sql = f.readAsStringSync();
      for (final fn in definedFunctions(sql).toSet()) {
        final earlier = previous[fn] ??
            _git(['show', '$base:supabase/schema/functions/$fn.sql'])?.split('\n').skip(2).join('\n');
        if (earlier != null) {
          final fault = shareFault(sql, fn, earlier);
          if (fault != null) faults.add('$name: $fault');
        }
        final now = definitionOf(sql, fn);
        if (now != null) previous[fn] = now;
      }
    }
    expect(faults, isEmpty,
        reason: 'put `-- restates NNNN: K of N lines change` above each long restatement, K counted against the newest '
            'earlier definition (tool/function_snapshot_predict.sh prints it for the snapshot at the base).');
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
    });
    test('SHARE', () {
      final body = [for (var i = 0; i < 88; i++) '  select $i;'].join('\n');
      String fn(String b) => 'CREATE OR REPLACE FUNCTION public.f(a integer)\n RETURNS void\n LANGUAGE sql\nAS \$function\$\n$b\n\$function\$';
      final old = fn(body);
      final one = fn(body.replaceFirst('select 3;', 'select 33;'));
      final lines = one.split('\n').length;
      expect(changedLines(old, one), 1);
      expect(shareFault('-- restates 1040: 1 of $lines lines change\n$one;', 'f', old), isNull);
      expect(shareFault('-- restates 1040: 2 of $lines lines change\n$one;', 'f', old), contains('says 2 of $lines'));
      expect(shareFault('-- restates 1040\n$one;', 'f', old), contains('say `-- restates NNNN: 1 of $lines lines change`'));
      // a second restatement in the branch counts against the first one, not against the base
      final two = fn(body.replaceFirst('select 3;', 'select 33;').replaceFirst('select 4;', 'select 44;'));
      expect(shareFault('-- restates 1048: 1 of $lines lines change\n$two;', 'f', one), isNull);
      expect(shareFault('-- restates 1048: 2 of $lines lines change\n$two;', 'f', one), isNotNull,
          reason: 'two lines differ from the base, one from the newest earlier definition');
      final short = fn([for (var i = 0; i < 70; i++) '  select $i;'].join('\n'));
      expect(shareFault('$short;', 'f', old), isNull, reason: '80 lines or fewer: exempt');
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
