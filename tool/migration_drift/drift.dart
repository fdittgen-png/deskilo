// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4552 -- whether a project's migration ledger and the repository's files agree. A project records, in
// `supabase_migrations.schema_migrations`, the statements it ran under each file's name; the replay in CI builds the
// database from the files. A ledger entry whose statements no file of that name produces is a body the repository
// cannot rebuild.
//
// Both sides are normalised the same way before they are compared: `--` comments dropped, runs of whitespace made one
// space, and the trailing version marker (`select public.set_deskilo_schema_version(N);`) taken off. What stays is
// what the database runs. Pure Dart: the CLI reads the files and the ledger, this compares them.

/// One ledger entry: the name a project recorded and the statements it ran (null: none recorded).
class LedgerEntry {
  const LedgerEntry({
    required this.version,
    required this.name,
    required this.statements,
  });

  final String version;
  final String name;
  final List<String>? statements;
}

/// How an entry stands against the repository.
enum DriftKind {
  /// The file of that name produces the recorded statements.
  agrees,

  /// The file and the recorded statements differ in what the database runs.
  differs,

  /// They differ only in comments inside a body: what runs is the same, the stored text is not.
  commentsOnly,

  /// No file of that name is in the repository.
  noFile,

  /// The project recorded no statements under that name.
  noStatements,
}

/// One entry's finding.
class DriftFinding {
  const DriftFinding(
    this.entry,
    this.kind, {
    this.statementIndex,
    this.recorded,
    this.file,
    this.routines = const [],
  });

  final LedgerEntry entry;
  final DriftKind kind;

  /// The first statement that differs (0-based), for [DriftKind.differs].
  final int? statementIndex;

  /// The two sides of that statement, normalised and cut short.
  final String? recorded;
  final String? file;

  /// The routines the differing statement defines, or the file's when it defines none.
  final List<String> routines;

  /// One line naming the file and what differs.
  String describe() => switch (kind) {
    DriftKind.agrees => '${entry.name}: agrees',
    DriftKind.commentsOnly =>
      '${entry.name}.sql differs from the ledger only in comments inside a body',
    DriftKind.noFile =>
      '${entry.name}: recorded on ${entry.version}, no file of that name',
    DriftKind.noStatements =>
      '${entry.name}: recorded on ${entry.version} without statements',
    DriftKind.differs =>
      '${entry.name}.sql differs from the ledger at statement ${statementIndex! + 1}'
          '${routines.isEmpty ? '' : ' (defines ${routines.join(', ')})'}\n'
          '  ledger: $recorded\n'
          '  file:   $file',
  };
}

final _marker = RegExp(
  r'select\s+public\.set_deskilo_schema_version\s*\(\s*\d+\s*\)\s*;?\s*$',
  caseSensitive: false,
);
final _space = RegExp(r'\s+');
final _blank = RegExp(r'\s');

/// A string continued on the next line: `'…'` newline `'…'` is one literal (SQL's string continuation).
final _continuation = RegExp(r"'[ \t]*\r?\n\s*'");
final _routine = RegExp(
  r'create\s+(?:or\s+replace\s+)?(?:function|procedure)\s+(?:public\.)?"?(\w+)"?',
  caseSensitive: false,
);
final _dollarTag = RegExp(r'\$(?:[A-Za-z_][A-Za-z_0-9]*)?\$');

/// [sql] cut into its statements at the semicolons outside quotes, dollar quotes and comments; `--` comments dropped.
List<String> splitStatements(String sql) {
  final out = <String>[];
  final current = StringBuffer();
  String? dollar;
  var quote = false;
  var i = 0;
  while (i < sql.length) {
    final c = sql[i];
    if (dollar != null) {
      if (sql.startsWith(dollar, i)) {
        current.write(dollar);
        i += dollar.length;
        dollar = null;
      } else {
        current.write(c);
        i++;
      }
      continue;
    }
    if (quote) {
      current.write(c);
      if (c == "'") quote = false;
      i++;
      continue;
    }
    if (c == '-' && sql.startsWith('--', i)) {
      final end = sql.indexOf('\n', i);
      i = end < 0 ? sql.length : end;
      continue;
    }
    if (c == "'") {
      quote = true;
    } else if (c == r'$') {
      final tag = _dollarTag.matchAsPrefix(sql, i);
      if (tag != null) {
        dollar = tag.group(0);
        current.write(dollar);
        i += dollar!.length;
        continue;
      }
    } else if (c == ';') {
      _flush(current, out);
      i++;
      continue;
    }
    current.write(c);
    i++;
  }
  _flush(current, out);
  return out;
}

void _flush(StringBuffer current, List<String> out) {
  final s = current.toString().trim();
  if (s.isNotEmpty) out.add(s);
  current.clear();
}

/// The statements of [sql] as they are compared: comments dropped, whitespace made one space, the trailing version
/// marker taken off.
List<String> normalisedStatements(String sql) {
  return [
    for (final st in _withoutMarker(splitStatements(sql)))
      st.replaceAll(_space, ' '),
  ];
}

/// [statement] as the database runs it: without any comment, a body's own included, and without the whitespace between
/// tokens, which a reformatted file moves (`( p_id` for `(p_id`, a list wrapped after a comma). Whitespace inside a
/// quoted string is kept: it is part of a value.
String withoutComments(String statement, {bool readable = false}) {
  final out = StringBuffer();
  var quote = false;
  var i = 0;
  while (i < statement.length) {
    final c = statement[i];
    if (quote) {
      final next = c == "'" ? _continuation.matchAsPrefix(statement, i) : null;
      if (next != null) {
        i = next.end; // the literal goes on: the closing quote, the line break and the opening quote are not text
        continue;
      }
      out.write(c);
      if (c == "'") quote = false;
      i++;
    } else if (c == "'") {
      quote = true;
      out.write(c);
      i++;
    } else if (statement.startsWith('--', i)) {
      final end = statement.indexOf('\n', i);
      i = end < 0 ? statement.length : end;
    } else if (statement.startsWith('/*', i)) {
      final end = statement.indexOf('*/', i + 2);
      i = end < 0 ? statement.length : end + 2;
    } else {
      if (readable || !_blank.hasMatch(c)) out.write(c);
      i++;
    }
  }
  return readable
      ? out.toString().replaceAll(_space, ' ').trim()
      : out.toString();
}

/// The two sides around their first differing character.
(String, String) _window(String a, String b) {
  var i = 0;
  while (i < a.length && i < b.length && a[i] == b[i]) {
    i++;
  }
  final from = i < 60 ? 0 : i - 60;
  String cut(String s) => s.length <= from
      ? ''
      : '${from > 0 ? '...' : ''}${s.substring(from, s.length < i + 100 ? s.length : i + 100)}';
  return (cut(a), cut(b));
}

List<String> _withoutMarker(List<String> all) =>
    all.isNotEmpty && _marker.hasMatch('${all.last.replaceAll(_space, ' ')};')
    ? all.sublist(0, all.length - 1)
    : all;

/// The routines [statement] defines.
List<String> routinesOf(String statement) => [
  for (final m in _routine.allMatches(statement)) m.group(1)!,
];

/// How [entry] stands against [fileText], the text of the file of its name (null: no such file).
DriftFinding compareEntry(LedgerEntry entry, String? fileText) {
  final recordedRaw = entry.statements;
  if (recordedRaw == null || recordedRaw.isEmpty) {
    return DriftFinding(entry, DriftKind.noStatements);
  }
  if (fileText == null) return DriftFinding(entry, DriftKind.noFile);
  final recorded = normalisedStatements(recordedRaw.join(';\n'));
  final file = normalisedStatements(fileText);
  final recordedRawStatements = _withoutMarker(
    splitStatements(recordedRaw.join(';\n')),
  );
  final fileRawStatements = _withoutMarker(splitStatements(fileText));
  final code = [for (final r in recordedRawStatements) withoutComments(r)];
  final fileCode = [for (final f in fileRawStatements) withoutComments(f)];
  String readableAt(List<String> all, int i) =>
      i < all.length ? withoutComments(all[i], readable: true) : '';
  final n = code.length > fileCode.length ? code.length : fileCode.length;
  for (var i = 0; i < n; i++) {
    final r = i < code.length ? code[i] : '';
    final f = i < fileCode.length ? fileCode[i] : '';
    if (r != f) {
      final rr = readableAt(recordedRawStatements, i);
      final ff = readableAt(fileRawStatements, i);
      final here = routinesOf(ff.isEmpty ? rr : ff);
      final (ledgerSide, fileSide) = _window(rr, ff);
      return DriftFinding(
        entry,
        DriftKind.differs,
        statementIndex: i,
        recorded: rr.isEmpty ? '(no statement)' : ledgerSide,
        file: ff.isEmpty ? '(no statement)' : fileSide,
        routines: here.isNotEmpty
            ? here
            : [
                for (var j = 0; j < fileRawStatements.length; j++)
                  ...routinesOf(readableAt(fileRawStatements, j)),
              ],
      );
    }
  }
  final sameText =
      recorded.length == file.length &&
      [for (var i = 0; i < file.length; i++) recorded[i] == file[i]]
          .every((x) => x);
  return DriftFinding(
    entry,
    sameText ? DriftKind.agrees : DriftKind.commentsOnly,
  );
}

/// Every entry of [ledger] against the files [fileOf] reads by name.
List<DriftFinding> compareLedger(
  List<LedgerEntry> ledger,
  String? Function(String name) fileOf,
) => [for (final e in ledger) compareEntry(e, fileOf(e.name))];

/// What a run prints: one line when the ledger agrees, else one block per entry that does not.
String report(List<DriftFinding> findings) {
  final off = [
    for (final f in findings)
      if (f.kind != DriftKind.agrees && f.kind != DriftKind.commentsOnly) f,
  ];
  final comments = [
    for (final f in findings)
      if (f.kind == DriftKind.commentsOnly) f.entry.name,
  ];
  final commentLine = comments.isEmpty
      ? ''
      : '\n${comments.length} differ only in comments inside a body: ${comments.join(', ')}';
  if (off.isEmpty) {
    return 'migration ledger agrees with the files: ${findings.length} entries$commentLine';
  }
  return [
    'migration ledger: ${off.length} of ${findings.length} entries do not agree with the files$commentLine',
    for (final f in off) f.describe(),
  ].join('\n');
}

final _numbered = RegExp(r'^(\d{4})_');

/// Where the ledger ends, and how the files after it stand against `supabase/APPLIED.sha256`: a project records nothing in
/// its ledger for a file applied by a query, so a later file is checked against the digest recorded when it was applied.
class AfterLedger {
  const AfterLedger({
    required this.lastEntry,
    required this.recorded,
    required this.changed,
    required this.unrecorded,
  });

  /// The ledger's last numbered entry (a name such as `0871_stock_goods_trace`); null when it holds none.
  final String? lastEntry;

  /// Files after it recorded with the digest they have now.
  final List<String> recorded;

  /// Files after it recorded with another digest: changed since they were applied.
  final List<String> changed;

  /// Files after it not recorded: not applied yet, or applied without being recorded.
  final List<String> unrecorded;

  String describe() {
    if (lastEntry == null) return 'the ledger holds no numbered entry';
    final total = recorded.length + changed.length + unrecorded.length;
    final parts = [
      '${recorded.length} recorded in supabase/APPLIED.sha256 with the digest they have now',
      if (changed.isNotEmpty)
        '${changed.length} recorded with another digest: ${changed.join(', ')}',
      if (unrecorded.isNotEmpty)
        '${unrecorded.length} not recorded (${unrecorded.first}${unrecorded.length > 1 ? ' .. ${unrecorded.last}' : ''})',
    ];
    return 'the ledger ends at $lastEntry; of the $total files after it, ${parts.join('; ')}';
  }
}

/// The files of [fileDigests] (name -> digest, `NNNN_x.sql`) after [ledger]'s last numbered entry, against [applied]
/// (the same shape, read from `supabase/APPLIED.sha256`).
AfterLedger afterLedger(
  List<LedgerEntry> ledger,
  Map<String, String> fileDigests,
  Map<String, String> applied,
) {
  int? numberOf(String name) => switch (_numbered.firstMatch(name)) {
    final m? => int.parse(m.group(1)!),
    null => null,
  };
  String? last;
  var lastNumber = -1;
  for (final e in ledger) {
    final n = numberOf(e.name);
    if (n != null && n < 9000 && n > lastNumber) {
      lastNumber = n;
      last = e.name;
    }
  }
  final after = [
    for (final f in fileDigests.keys)
      if ((numberOf(f) ?? -1) > lastNumber && (numberOf(f) ?? 0) < 9000) f,
  ]..sort();
  return AfterLedger(
    lastEntry: last,
    recorded: [
      for (final f in after)
        if (applied[f] == fileDigests[f]) f,
    ],
    changed: [
      for (final f in after)
        if (applied.containsKey(f) && applied[f] != fileDigests[f]) f,
    ],
    unrecorded: [
      for (final f in after)
        if (!applied.containsKey(f)) f,
    ],
  );
}
