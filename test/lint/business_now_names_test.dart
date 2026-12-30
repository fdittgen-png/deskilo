// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The database reads a name inside a function only when its line runs: `business_now(s.workspace_id)` after the statement in which
// `s` stood replays without a word and stops the first person who gets there. So the name of the business is looked up here: it is
// an argument, a variable, the row of a trigger, or an alias of that very statement.
//
// Read are the functions as they stand after every migration (supabase/schema/functions).
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// Where the functions stand, one file per name.
const _folder = 'supabase/schema/functions';

/// A question for the time or the day of a business, with the name it hands in.
final _asked = RegExp(r'business_(?:now|country_day)\(([a-z_]\w*)(\.\w+)?\)');

/// The names in the declarations of a function and of each block inside it.
final _declarations = RegExp(r'\bdeclare\b(.*?)\bbegin\b', dotAll: true, caseSensitive: false);

/// The questions of [sql], one or more functions, whose name nothing in reach explains.
List<String> unknownBusinesses(String sql) {
  final result = <String>[];
  for (final one in sql.replaceAll(RegExp(r'--[^\n]*'), '').split(RegExp('(?=CREATE OR REPLACE FUNCTION)'))) {
    final start = one.indexOf(r'AS $function$');
    if (start < 0) continue;
    final head = one.substring(0, start), body = one.substring(start);
    final known = {
      for (final m in RegExp(r'(\w+) ').allMatches(head.split(' RETURNS ').first)) m[1]!,
      for (final d in _declarations.allMatches(body))
        for (final m in RegExp(r'(?:^|;)\s*(\w+)\s').allMatches(d[1]!)) m[1]!,
      if (head.contains(' RETURNS trigger')) ...{'new', 'old'},
    };
    for (final m in _asked.allMatches(body)) {
      final name = m[1]!;
      if (known.contains(name)) continue;
      final end = body.indexOf(';', m.end);
      final statement = body.substring(body.lastIndexOf(';', m.start) + 1, end < 0 ? body.length : end);
      final alias = m[2] == null
          // a bare column: only of the one table that is written
          ? RegExp(r'\bupdate\s+(?:public\.)?\w+\s+set\b', caseSensitive: false)
          : RegExp(r'(?:\b(?:from|join|update|into|using)\s+(?:lateral\s+)?(?:public\.)?\w+|,\s*public\.\w+|\))\s+(?:as\s+)?' + name + r'\b(?!\s*\.)', caseSensitive: false);
      if (!alias.hasMatch(statement)) result.add(m[0]!);
    }
  }
  return result;
}

void main() {
  test('a name of another statement is found, and one of the statement itself is not', () {
    String function(String body) => 'CREATE OR REPLACE FUNCTION public.f(p_ws uuid)\n RETURNS void\nAS \$function\$\ndeclare\n  v_row public.t;\nbegin\n$body\nend\n\$function\$';
    expect(unknownBusinesses(function('perform 1 from public.t s; update public.o set at = public.business_now(s.workspace_id) where id = 1;')),
        ['business_now(s.workspace_id)']);
    expect(unknownBusinesses(function('update public.o set at = public.business_now(v_other.workspace_id);')), ['business_now(v_other.workspace_id)']);
    expect(unknownBusinesses(function('x := public.business_now(workspace_id);')), ['business_now(workspace_id)']);
    expect(unknownBusinesses(function('x := public.business_now(v_row.workspace_id); y := public.business_now(p_ws);')), isEmpty);
    expect(unknownBusinesses(function('update public.o s set at = public.business_now(s.workspace_id);')), isEmpty);
    expect(unknownBusinesses(function('update public.o set at = public.business_now(workspace_id) where id = 1;')), isEmpty);
  });

  test('each function names a business that it knows where it asks for its time', () {
    final files = sqlFiles(_folder);
    expect(files.length, greaterThan(1000), reason: 'the functions are read from $_folder');
    final wrong = {
      for (final f in files)
        if (unknownBusinesses(f.readAsStringSync()) case final found when found.isNotEmpty) f.uri.pathSegments.last: found,
    };
    expect(wrong, isEmpty, reason: 'name an argument, a variable or an alias of the same statement');
  });
}
