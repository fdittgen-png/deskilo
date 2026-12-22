// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4397 part 4, #4563 -- the share line a long restatement carries: `-- restates NNNN: K of N lines change`, N the lines
// of the definition in the migration, K those not in the newest earlier definition (an earlier migration of the branch
// that restates the function, else its snapshot at the merge base with master). One counting, read by the lint
// (test/lint/migration_review_classes_test.dart) and printed by tool/migration_predict.sh.
//
// K is what the author counted when writing the migration, and is not compared again. The definition it counts against
// moves without anybody touching the migration: a lower migration patches the function first, or the previous batch
// reaches master with such a patch. N depends on the migration alone, so it is checked. A patch lost by a restatement is
// what test/lint/anchored_patch_test.dart refuses.

/// The first migration whose long restatements state their share of changed lines.
const String shareFrom = '1048';

/// A definition longer than this many lines states its share.
const int shareOver = 80;

final _lineComment = RegExp(r'--[^\n]*');
final _create = RegExp(r'create\s+or\s+replace\s+function\s+public\.([a-z0-9_]+)', caseSensitive: false);
final _restatesShare = RegExp(r'--\s*restates\s+(\d{4}):\s*(\d+)\s+of\s+(\d+)\s+lines?\s+changes?');

/// The public functions [sql] creates, in order (comments left out).
List<String> definedFunctions(String sql) =>
    [for (final m in _create.allMatches(sql.replaceAll(_lineComment, ''))) m.group(1)!.toLowerCase()];

/// The whole definition of public.[fn] in [sql] -- from `create or replace function` to the end of its body -- or null.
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

/// The body of the definition [def] -- the text between its dollar-quote tags -- or null without one. A migration's
/// `create or replace function ... as $fn$` and a snapshot's `pg_get_functiondef` header (`RETURNS ... AS $function$`)
/// differ in form, never in what the body does: the share counts bodies, so where the earlier definition lives (a
/// migration of the branch or the snapshot at the merge base) does not change it (#4573).
String? bodyOf(String def) {
  final open = RegExp(r'\bas\s+(\$[A-Za-z_]*\$)', caseSensitive: false).firstMatch(def);
  if (open == null) return null;
  final tag = open.group(1)!;
  final close = def.indexOf(tag, open.end);
  return close < 0 ? null : def.substring(open.end, close);
}

/// The lines of [next] that are not in [previous] (a longest common subsequence of the lines, trailing blanks ignored).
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

/// The share the restatement of [fn] in [sql] must state against [previous] (`K of N lines change`), or null when the
/// definition is missing or not longer than [shareOver] lines.
String? shareWanted(String sql, String fn, String previous) {
  final next = definitionOf(sql, fn);
  if (next == null) return null;
  final lines = next.split('\n').length;
  if (lines <= shareOver) return null;
  return '${changedLines(bodyOf(previous) ?? previous, bodyOf(next) ?? next)} of $lines lines change';
}

/// What the restatement of [fn] in [sql] must say, given the newest earlier definition [previous] (from migration
/// [restates], when known): a message when its definition is longer than [shareOver] lines and the share line is missing
/// or counts another body, else null. How many lines change is the author's statement (see the top of this file).
String? shareFault(String sql, String fn, String previous, {String? restates}) {
  final want = shareWanted(sql, fn, previous);
  if (want == null) return null;
  final m = _create.allMatches(sql).firstWhere((x) => x.group(1)!.toLowerCase() == fn);
  final near = sql.substring(0, m.start).split('\n').reversed.take(4).join('\n');
  final said = _restatesShare.firstMatch(near);
  final lines = int.parse(want.split(' ')[2]);
  if (said == null) return '$fn: say `-- restates ${restates ?? 'NNNN'}: $want` ($lines lines restated whole)';
  if (int.parse(said.group(3)!) != lines) {
    return '$fn: says ${said.group(2)} of ${said.group(3)}, but its body has $lines lines: $want';
  }
  return null;
}

/// One long restatement of the branch: the migration, the function, the share it must state, and what is wrong (null
/// when the migration already says it).
/// [restates] is the number of the newest earlier migration that defines the function whole (what the line names), null
/// when none does.
typedef ShareCheck = ({String migration, String fn, String? restates, String want, String? fault});

/// The long restatements of the branch's own migrations ([migrations]: name and text, in order; [onMaster] says which
/// are on master already), each against the newest earlier definition: an earlier one of the branch, else
/// [snapshotAtBase] (the function's snapshot at the merge base, without its two header lines).
List<ShareCheck> branchShares(
  List<({String name, String sql})> migrations, {
  required bool Function(String name) onMaster,
  required String? Function(String fn) snapshotAtBase,
}) {
  final previous = <String, String>{};
  // the newest migration defining each function whole, master's included: the number the line names
  final lastWhole = <String, String>{};
  final out = <ShareCheck>[];
  for (final f in migrations) {
    final number = f.name.split('_').first;
    final checked = f.name.compareTo(shareFrom) >= 0 && !onMaster(f.name);
    for (final fn in definedFunctions(f.sql).toSet()) {
      if (checked) {
        final earlier = previous[fn] ?? snapshotAtBase(fn);
        if (earlier != null) {
          final restates = lastWhole[fn];
          final want = shareWanted(f.sql, fn, earlier);
          if (want != null) {
            out.add((migration: f.name, fn: fn, restates: restates, want: want, fault: shareFault(f.sql, fn, earlier, restates: restates)));
          }
        }
        final now = definitionOf(f.sql, fn);
        if (now != null) previous[fn] = now;
      }
      if (definitionOf(f.sql, fn) != null) lastWhole[fn] = number;
    }
  }
  return out;
}
