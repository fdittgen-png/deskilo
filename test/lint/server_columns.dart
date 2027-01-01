// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4677 -- the columns the schema has, read without a database: the data dictionary (`docs/database/columns.csv`,
// refreshed after a merge) and what the migrations of the tree add to it (a table they create, a column they add or
// rename). Pure Dart over strings, so the cases that prove the lint can fail are written as small sources.

/// The columns of each table or view, by name, from the dictionary's CSV (`schema,object,kind,position,column,…`).
Map<String, Set<String>> dictionaryColumns(String csv) {
  final columns = <String, Set<String>>{};
  for (final line in csv.split('\n').skip(1)) {
    final cells = line.split(',');
    if (cells.length < 5 || cells[0] != 'public') continue;
    (columns[cells[1]] ??= {}).add(cells[4]);
  }
  return columns;
}

final _createTable = RegExp(
  r'create\s+table\s+(?:if\s+not\s+exists\s+)?public\.([a-z0-9_]+)\s*\(',
  caseSensitive: false,
);
final _createView = RegExp(
  r'create\s+(?:or\s+replace\s+)?(?:materialized\s+)?view\s+(?:if\s+not\s+exists\s+)?public\.([a-z0-9_]+)',
  caseSensitive: false,
);
final _addColumn = RegExp(
  r'alter\s+table\s+(?:if\s+exists\s+)?(?:only\s+)?public\.([a-z0-9_]+)\s+([^;]*)',
  caseSensitive: false,
);
// A computed field: `function public.min_age_in_force(s public.services)` is read as a column of services.
final _computed = RegExp(
  r'function\s+public\.([a-z0-9_]+)\s*\(\s*(?:[a-z_][a-z0-9_]*\s+)?(?:public\.)?([a-z0-9_]+)\s*\)',
  caseSensitive: false,
);
final _systemColumns = RegExp(
  r"ensure_system_columns\(\s*'(?:public\.)?([a-z0-9_]+)'",
  caseSensitive: false,
);

/// The columns a `create table`'s [body] (between its brackets) declares: the first word of each top-level part
/// that is not a constraint.
Set<String> declaredColumns(String body) {
  final parts = <String>[];
  var depth = 0;
  final buf = StringBuffer();
  for (final ch in body.split('')) {
    if (ch == '(') depth++;
    if (ch == ')') depth--;
    if (ch == ',' && depth == 0) {
      parts.add(buf.toString());
      buf.clear();
    } else {
      buf.write(ch);
    }
  }
  parts.add(buf.toString());
  const constraints = {
    'constraint',
    'primary',
    'unique',
    'check',
    'foreign',
    'exclude',
    'like',
  };
  return {
    for (final p in parts)
      if (RegExp(r'^\s*(?:--[^\n]*\n\s*)*"?([a-z_][a-z0-9_]*)"?')
              .firstMatch(p.toLowerCase())
          case final m?)
        if (!constraints.contains(m.group(1))) m.group(1)!,
  };
}

/// What the [migrations] of the tree add to the dictionary: each table they create with its columns (the system
/// columns too when `ensure_system_columns` stamps it, [system] naming them), each column they add or rename to, and
/// the views they create (whose columns the syntax does not give: an empty set means "any").
({Map<String, Set<String>> columns, Set<String> views}) migrationColumns(
  Iterable<String> migrations, {
  required Set<String> system,
}) {
  final columns = <String, Set<String>>{};
  final views = <String>{};
  for (final raw in migrations) {
    final sql = raw.replaceAll(RegExp(r'--[^\n]*'), '');
    for (final m in _createTable.allMatches(sql)) {
      final open = m.end - 1;
      var depth = 0;
      var end = open;
      for (var i = open; i < sql.length; i++) {
        if (sql[i] == '(') depth++;
        if (sql[i] == ')' && --depth == 0) {
          end = i;
          break;
        }
      }
      (columns[m.group(1)!.toLowerCase()] ??= {}).addAll(
        declaredColumns(sql.substring(open + 1, end)),
      );
    }
    for (final m in _computed.allMatches(sql)) {
      (columns[m.group(2)!.toLowerCase()] ??= {}).add(
        m.group(1)!.toLowerCase(),
      );
    }
    for (final m in _systemColumns.allMatches(sql)) {
      (columns[m.group(1)!.toLowerCase()] ??= {}).addAll(system);
    }
    for (final m in _addColumn.allMatches(sql)) {
      final table = m.group(1)!.toLowerCase();
      final actions = m.group(2)!;
      for (final a in RegExp(
        r'add\s+column\s+(?:if\s+not\s+exists\s+)?"?([a-z_][a-z0-9_]*)',
        caseSensitive: false,
      ).allMatches(actions)) {
        (columns[table] ??= {}).add(a.group(1)!.toLowerCase());
      }
      for (final r in RegExp(
        r'rename\s+column\s+[a-z0-9_"]+\s+to\s+"?([a-z_][a-z0-9_]*)',
        caseSensitive: false,
      ).allMatches(actions)) {
        (columns[table] ??= {}).add(r.group(1)!.toLowerCase());
      }
    }
    for (final m in _createView.allMatches(sql)) {
      views.add(m.group(1)!.toLowerCase());
    }
  }
  return (columns: columns, views: views);
}

/// The columns [touched] (table -> columns named, with where each is named) that the schema does not have: one line
/// per column, `site: table.column`. A table the schema does not know at all is named once; a view the tree creates
/// and the dictionary does not list is taken on trust (its columns are a query's).
List<String> unknownColumns(
  Map<String, ({Set<String> columns, Map<String, String> sites})> touched, {
  required Map<String, Set<String>> dictionary,
  required Map<String, Set<String>> added,
  required Set<String> views,
}) {
  final problems = <String>[];
  for (final MapEntry(key: table, value: t) in touched.entries) {
    final known = {...?dictionary[table], ...?added[table]};
    if (known.isEmpty) {
      if (views.contains(table)) continue;
      problems.add('$table: no table or view of that name in the schema');
      continue;
    }
    for (final c in t.columns.toList()..sort()) {
      if (!known.contains(c)) {
        problems.add(
          '${t.sites[c] ?? '?'}: $table.$c is not a column of $table',
        );
      }
    }
  }
  return problems;
}

/// #5918 -- what the app reads and no one signed in may: each column of [reads] (table -> column -> where, `*` for a question
/// for all of them) that the list of rights ([grants], the lines of `assets/instance/grants.txt`) opens neither with its table
/// nor by itself. The server refuses the whole question for one such column. [known] are the columns of a table: a computed
/// field is a function with a right of its own, so a name that is no column is left to [unknownColumns].
List<String> closedColumns(
  Map<String, Map<String, String>> reads, {
  required Iterable<String> grants,
  required Map<String, Set<String>> known,
}) {
  final open = {
    for (final line in grants)
      if (line.endsWith(' select')) line.split(' ').first,
  };
  return [
    for (final MapEntry(key: table, value: columns) in reads.entries)
      if (!open.contains(table))
        for (final MapEntry(key: column, value: site) in columns.entries)
          if (!open.contains('$table.$column') &&
              (column == '*' || (known[table]?.contains(column) ?? false)))
            '$site: $table.$column may not be read by somebody signed in',
  ];
}
