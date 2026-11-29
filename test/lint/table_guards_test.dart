// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4399 -- a new table gets its guards from `ensure_table_guards(...)` (1017), as it gets its system columns from
// `ensure_system_columns`: row level security, the read policy, client writes only where named, the restrictive
// `mcp_delegated_deny` and, for a table without workspace_id, `personal_native_session`. Until 1017 each table wrote them
// by hand, 29 identical `mcp_delegated_deny` policies in 0809–0890 and 13 more by 1012. From 1018 on, a migration that
// creates a table of public calls the helper for it, and writes no `mcp_delegated_deny` by hand.
//
// The migrations up to 1017 keep what they have (applied files never change).
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The last migration that may write the guards by hand: the one that adds the helper.
const _lastByHand = '1017';

final _createTable = RegExp(
  r'create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?([a-z_][a-z0-9_]*)\s*\(',
  caseSensitive: false,
);
final _handDeny = RegExp(
  r'create\s+policy\s+mcp_delegated_deny\b',
  caseSensitive: false,
);

/// `NNNN: <what>` for each migration after [after] that creates a table without `ensure_table_guards` for it, or writes
/// `mcp_delegated_deny` by hand. [sources] maps a migration's four-digit number to its text; comments are not read.
List<String> unguardedTables(
  Map<String, String> sources, {
  String after = _lastByHand,
}) {
  final found = <String>[];
  for (final MapEntry(key: number, value: text) in sources.entries) {
    if (number.compareTo(after) <= 0) continue;
    final code = text.replaceAll(RegExp(r'--[^\n]*'), '');
    for (final m in _createTable.allMatches(code)) {
      final table = m.group(1)!;
      final guarded = RegExp(
        "ensure_table_guards\\s*\\(\\s*'(?:public\\.)?${RegExp.escape(table)}'",
        caseSensitive: false,
      );
      if (!guarded.hasMatch(code)) {
        found.add('$number: $table has no ensure_table_guards');
      }
    }
    if (_handDeny.hasMatch(code)) {
      found.add(
        '$number: mcp_delegated_deny written by hand (ensure_table_guards writes it)',
      );
    }
  }
  return found..sort();
}

void main() {
  test('every table a migration after 1017 creates gets its guards from ensure_table_guards', () {
    final found = unguardedTables({
      for (final f in sqlFiles('supabase/migrations'))
        f.uri.pathSegments.last.substring(0, 4): f.readAsStringSync(),
    });
    expect(
      found,
      isEmpty,
      reason:
          'A new table calls select public.ensure_table_guards(\'public.<table>\', <read permissions>, <write '
          'permissions>) -- 1017 -- after ensure_system_columns, instead of writing its policies:\n  ${found.join('\n  ')}',
    );
  });

  test('the lint can fail: an unguarded table and a hand-written deny are found; a guarded table and a comment are not', () {
    const unguarded = '''
create table public.widgets (id uuid primary key, workspace_id uuid not null);
select public.ensure_system_columns('widgets');''';
    const handDeny = '''
create table public.gadgets (id uuid primary key, workspace_id uuid not null);
select public.ensure_table_guards('public.gadgets');
create policy mcp_delegated_deny on public.gadgets as restrictive for all to authenticated using (not public.mcp_is_delegated());''';
    const clean = '''
-- create table public.ghosts (id uuid); create policy mcp_delegated_deny on public.ghosts
create table if not exists public.tools (id uuid primary key, workspace_id uuid not null);
select public.ensure_system_columns('tools');
select public.ensure_table_guards('tools', array['manageStock']);''';
    expect(
      unguardedTables({'1018': unguarded, '1019': handDeny, '1020': clean}),
      [
        '1018: widgets has no ensure_table_guards',
        '1019: mcp_delegated_deny written by hand (ensure_table_guards writes it)',
      ],
    );
    expect(
      unguardedTables({'1017': unguarded}),
      isEmpty,
      reason: 'the migrations up to 1017 keep their hand-written guards',
    );
  });
}
