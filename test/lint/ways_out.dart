// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reading behind docs/domain/WAYS_OUT.md: what calls out of DesKilo in
// the sources, what the page says of it, and what the two disagree about.
// Everything here takes texts and gives texts back, so the test can hand in a
// made-up way out and see it named.

/// The page every way out stands on.
const String waysOutPage = 'docs/domain/WAYS_OUT.md';

/// The tables that look like the state of a way out and are none, each with
/// the reason.
const Map<String, String> noWayOut = {
  'stock_lots': 'its unknown state is the cost of the goods, nothing was sent',
};

/// The sources a check reads, as texts.
class WaysOutSources {
  const WaysOutSources({
    required this.databaseFunctions,
    required this.serverFiles,
    required this.contract,
    required this.columns,
    required this.jobs,
    required this.appFiles,
  });

  /// The body of every database function as it stands now, by its name.
  final Map<String, String> databaseFunctions;

  /// The TypeScript of the server functions, by its path below
  /// supabase/functions.
  final Map<String, String> serverFiles;

  /// The text of the database's contract, one line per constraint.
  final String contract;

  /// The columns of every table, by the table's name.
  final Map<String, Set<String>> columns;

  /// The names of the scheduled jobs.
  final Set<String> jobs;

  /// The paths of the app's own files.
  final Set<String> appFiles;

  /// These sources with a few more entries: how the test makes something up.
  WaysOutSources plus({
    Map<String, String> databaseFunctions = const {},
    Map<String, String> serverFiles = const {},
    String contract = '',
    Map<String, Set<String>> columns = const {},
  }) => WaysOutSources(
    databaseFunctions: {...this.databaseFunctions, ...databaseFunctions},
    serverFiles: {...this.serverFiles, ...serverFiles},
    contract: '${this.contract}\n$contract',
    columns: {...this.columns, ...columns},
    jobs: jobs,
    appFiles: appFiles,
  );
}

/// One row of the page's table: its cells, in the order of the columns.
class WayOutRow {
  const WayOutRow(this.cells);
  final List<String> cells;

  /// What the row is called.
  String get name => cells.first;

  /// The names in backticks in the cell of the functions.
  Set<String> get callers => _named(cells[2]);

  /// The names in backticks in the cell of the state.
  Set<String> get state => _named(cells[3]);

  /// The tables the cell of the state names, with or without a column.
  Set<String> get tables => {for (final s in state) s.split('.').first};

  /// Every name in backticks, in any cell.
  Set<String> get everyName => cells.expand(_named).toSet();
}

/// How many columns the table has: the way out, what leaves, the functions,
/// the state, the repetition, who tries again, what undoes it, who is told
/// and the gap.
const int waysOutColumns = 9;

Set<String> _named(String cell) => {
  for (final m in RegExp('`([^`]+)`').allMatches(cell)) m.group(1)!,
};

/// The rows of the table on [page]. A line of the table with another number of
/// cells is a mistake of the page and throws, so no row is passed over.
List<WayOutRow> waysOutRows(String page) {
  final lines = page.split('\n');
  final head = lines.indexWhere((l) => l.startsWith('| Way out |'));
  if (head < 0) return const [];
  return [
    for (final line in lines.skip(head + 2).takeWhile((l) => l.startsWith('|')))
      _row(line),
  ];
}

WayOutRow _row(String line) {
  final parts = line.trim().split('|');
  final cells = [
    for (final c in parts.sublist(1, parts.length - 1)) c.trim(),
  ];
  if (cells.length != waysOutColumns || cells.any((c) => c.isEmpty)) {
    throw FormatException(
      '$waysOutPage: a row needs $waysOutColumns filled cells: $line',
    );
  }
  return WayOutRow(cells);
}

/// The database functions that ask pg_net for a call.
Set<String> databaseCallers(Map<String, String> functions) => {
  for (final MapEntry(key: name, value: sql) in functions.entries)
    if (_databaseCall.hasMatch(sql.replaceAll(RegExp(r'--[^\n]*'), ''))) name,
};

final _databaseCall = RegExp(r'\bnet\.http_\w+\s*\(', caseSensitive: false);

/// The server functions that call out, themselves or through a file they
/// import: whatever their index.ts reaches is read, tests are not.
Set<String> serverCallers(Map<String, String> files) => {
  for (final path in files.keys)
    if (path.endsWith('/index.ts') && _reaches(files, path))
      path.substring(0, path.indexOf('/')),
};

bool _reaches(Map<String, String> files, String start) {
  final seen = <String>{};
  final open = [start];
  while (open.isNotEmpty) {
    final path = open.removeLast();
    final text = files[path];
    if (text == null || !seen.add(path)) continue;
    final code = _withoutComments(text);
    if (_serverCall.hasMatch(code.replaceAll(_quoted, '""')) ||
        _mailLibrary.hasMatch(code)) {
      return true;
    }
    for (final m in _import.allMatches(code.replaceAll(_typeImport, ''))) {
      open.add(Uri.parse(path).resolve(m.group(1)!).path);
    }
  }
  return false;
}

/// Comments go; the two slashes of an address stay.
String _withoutComments(String code) => code
    .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
    .replaceAll(RegExp(r'(?<!:)//[^\n]*'), '')
    .replaceAll(RegExp(r'\btypeof\s+fetch\b'), '');

final _quoted = RegExp(r'"[^"\n]*"');
final _import = RegExp(r'(?:from|import)\s*\(?\s*"(\.[^"]+)"');
final _typeImport = RegExp(r'import\s+type\s[^;]*?from\s*"[^"]+"');

/// The global fetch as a value, or a connection of its own. A parameter or a
/// property called fetch does not count: whoever fills it uses the global one.
final _serverCall = RegExp(
  r'(?<![.\w$])fetch\b(?!\s*\??\s*:)|\bDeno\.connect|\bnew WebSocket\b',
);
final _mailLibrary = RegExp(r'"[^"\n]*(?:nodemailer|denomailer|smtp)[^"\n]*"');

/// The columns that count or time the attempts of a sending.
const Set<String> attemptColumns = {
  'attempts',
  'next_attempt_at',
  'last_attempt_at',
  'last_error',
  'query_error',
  'net_request_id',
};

/// The tables that keep an outcome nobody knows, or the attempts of a sending,
/// each with what gave it away.
Map<String, String> attemptTables(
  String contract,
  Map<String, Set<String>> columns,
) => {
  for (final MapEntry(key: table, value: names) in columns.entries)
    if (names.any(attemptColumns.contains))
      table: names.where(attemptColumns.contains).join(', '),
  for (final line in contract.split('\n'))
    if (_unknownState.firstMatch(line) case final m?)
      m.group(1)!: 'the state ${m.group(2)}',
};

final _unknownState = RegExp(
  r"^constraint (\w+)\.\S+ CHECK .*\b\w*(?:state|status|outcome|phase) = "
  r".*'(\w*(?:unknown|unconfirmed|uncertain)\w*)'",
);

/// What [page] and [sources] disagree about, one sentence each; empty when
/// every way out stands on the page and every name on it exists.
List<String> waysOutProblems(
  String page,
  WaysOutSources sources, {
  Map<String, String> exempt = noWayOut,
}) {
  final rows = waysOutRows(page);
  final callers = {for (final r in rows) ...r.callers};
  final tables = {for (final r in rows) ...r.tables};
  final found = attemptTables(sources.contract, sources.columns);
  String write(String cell) =>
      'write it into the cell "$cell" of its row in $waysOutPage, or a new row';
  return [
    for (final f in databaseCallers(sources.databaseFunctions))
      if (!callers.contains('$f()'))
        'the database function $f() calls out and stands in no row: '
            '${write('Functions that call out')}',
    for (final f in serverCallers(sources.serverFiles))
      if (!callers.contains(f))
        'the server function $f calls out and stands in no row: '
            '${write('Functions that call out')}',
    for (final MapEntry(key: table, value: why) in found.entries)
      if (!tables.contains(table) && !exempt.containsKey(table))
        'the table $table keeps attempts ($why) and stands in no row: '
            '${write('State kept in')}; is it no way out, name it in '
            'noWayOut with the reason',
    for (final table in exempt.keys)
      if (!found.containsKey(table))
        'noWayOut names $table, which no rule finds any more: take it out',
    for (final row in rows) ..._gone(row, sources),
  ]..sort();
}

/// The names in [row] that exist nowhere any more.
Iterable<String> _gone(WayOutRow row, WaysOutSources sources) sync* {
  final functions = {
    for (final p in sources.serverFiles.keys)
      if (p.endsWith('/index.ts')) p.substring(0, p.indexOf('/')),
  };
  String gone(String what, String name) =>
      'the row "${row.name}" of $waysOutPage names the $what $name, '
      'which does not exist: correct the row';
  for (final name in row.everyName) {
    if (name.endsWith('()')) {
      final f = name.substring(0, name.length - 2);
      if (!sources.databaseFunctions.containsKey(f)) {
        yield gone('database function', name);
      }
    } else if (name.startsWith('deskilo-') && !row.callers.contains(name)) {
      if (!sources.jobs.contains(name)) yield gone('job', name);
    } else if (_column.firstMatch(name) case final m?) {
      if (sources.columns[m.group(1)]?.contains(m.group(2)) != true) {
        yield gone('column', name);
      }
    } else if (row.callers.contains(name)) {
      final app = name.startsWith('lib/');
      if (!(app ? sources.appFiles : functions).contains(name)) {
        yield gone(app ? 'file' : 'server function', name);
      }
    } else if (row.state.contains(name) && !sources.columns.containsKey(name)) {
      yield gone('table', name);
    }
  }
}

final _column = RegExp(r'^([a-z_]+)\.([a-z_]+)$');
