// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a migration writes to the tables of a business, and whether it writes there while a business rests too. The rule on it is
// `migration_rest_test.dart`.

/// The tables whose rows the server refuses to change while their business rests, read from the text of
/// `assets/instance/contract.txt`: the list of triggers the database itself gave, so a new table is in it by itself.
Set<String> tablesWithRestGuards(String contract) => {
      for (final m in RegExp(r'^trigger (\w+)\.zy_rest_update ', multiLine: true).allMatches(contract)) m.group(1)!,
    };

/// A word that writes rows, and the table behind it as far as the text names it. `%I` is a table that `format` puts in.
final _write = RegExp(
  r'\b(insert\s+into|update|delete\s+from|merge\s+into)\b\s*(?:only\b\s*)?(?:"?public"?\s*\.\s*)?(?:(%[\d$]*[Is])|"?(\w+)"?)?',
  caseSensitive: false,
);

/// `truncate` with all it names, up to the end of the statement.
final _truncate = RegExp(r'\btruncate\b([^;]*)', caseSensitive: false);

/// The call that lets a migration write at rest, and the one that ends it; the line that makes or revokes them is no call.
final _opens = RegExp(r'\b(?:select|perform)\s+(?:public\s*\.\s*)?rest_lets_migration\s*\(\s*\)', caseSensitive: false);
final _closes = RegExp(r'\b(?:select|perform)\s+(?:public\s*\.\s*)?rest_lets_nobody\s*\(\s*\)', caseSensitive: false);

/// The setting itself, given a value without the two functions. Read from the text as written: its name stands in quotes.
final _byHand = RegExp(
  r"(?:\bset_config\s*\(\s*'|\bset\s+(?:local\s+|session\s+)?)deskilo\.(?:rest_lets|at_rest)\b",
  caseSensitive: false,
);

/// The comment that says why a statement may be refused at rest; the reason is part of it.
final _reason = RegExp(r'^--[ \t]*rest:[ \t]*\S');

/// Why the migration [sql] would stop at a business at rest, or leave it open: one sentence for each place, with its line.
/// [guarded] are the tables that refuse a write at rest.
List<String> restProblems(String sql, Set<String> guarded) {
  final read = _Reader(sql)..read(0, sql.length);
  final code = read.code;
  int line(int at) => '\n'.allMatches(sql.substring(0, at)).length + 1;
  // each event with its place, then judged in the order of the file
  final events = <({int at, int end, _Kind kind, String table})>[
    for (final m in _opens.allMatches(code)) (at: m.start, end: m.end, kind: _Kind.opens, table: ''),
    for (final m in _closes.allMatches(code)) (at: m.start, end: m.end, kind: _Kind.closes, table: ''),
    for (final m in _byHand.allMatches(sql))
      // the first letter is code: neither a comment nor the body of a function
      if (code[m.start] == sql[m.start]) (at: m.start, end: m.end, kind: _Kind.byHand, table: ''),
    for (final m in _write.allMatches(code))
      if (m.group(3) case final name? when guarded.contains(name.toLowerCase()))
        (at: m.start, end: m.end, kind: _Kind.writes, table: name.toLowerCase())
      else if (m.group(3) == null && read.isExecuted(m.start))
        (at: m.start, end: m.end, kind: _Kind.writes, table: 'a table named only while it runs'),
    for (final m in _truncate.allMatches(code))
      for (final name in RegExp(r'\w+').allMatches(m.group(1)!).map((w) => w.group(0)!.toLowerCase()))
        if (guarded.contains(name)) (at: m.start, end: m.end, kind: _Kind.empties, table: name),
  ]..sort((a, b) => a.at.compareTo(b.at));

  final problems = <String>[];
  ({int at, int end})? open;
  for (final e in events) {
    switch (e.kind) {
      case _Kind.opens:
        open ??= (at: e.at, end: e.end);
      case _Kind.closes:
        open = null;
      case _Kind.byHand:
        problems.add('line ${line(e.at)}: the setting is written by hand; rest_lets_migration() and rest_lets_nobody() do that');
      case _Kind.writes:
        // a call inside the same statement may run after the first row
        final let = open != null && code.substring(open.end, e.at).contains(';');
        if (!let && !read.hasReason(e.at)) problems.add('line ${line(e.at)}: ${e.table} is written and a business at rest refuses it');
      case _Kind.empties:
        if (!read.hasReason(e.at)) problems.add('line ${line(e.at)}: ${e.table}: a business at rest lets no table be emptied');
    }
  }
  if (open != null) problems.add('line ${line(open.at)}: rest_lets_nobody() does not follow the call');
  return problems;
}

/// What stands at a place of a migration, as far as the rule asks.
enum _Kind { opens, closes, byHand, writes, empties }

/// A migration without all that it does not run itself: comments, texts and the bodies of functions are blanks of the same
/// length, so a place in [code] is the same place in the file.
class _Reader {
  _Reader(this.sql) : _code = [for (final c in sql.split('')) if (c == '\n') c else ' '];

  /// The migration as written.
  final String sql;

  final List<String> _code;

  /// The comments that name a reason, by their place.
  final _reasons = <int>[];

  /// The texts an `execute` runs.
  final _executed = <({int from, int to})>[];

  /// What the file runs, with blanks for the rest.
  late final String code = _code.join();

  static final _tag = RegExp(r'\$(?:[A-Za-z_]\w*)?\$');
  static final _routine = RegExp(r'^create\s+(?:or\s+replace\s+)?(?:function|procedure)\b', caseSensitive: false);
  static final _block = RegExp(r'^do\b', caseSensitive: false);
  static final _execute = RegExp(r'\bexecute\s+(?:format\s*\(\s*)?e?$', caseSensitive: false);
  static final _writes = RegExp(r'^\s*(?:with|insert|update|delete|merge|truncate)\b', caseSensitive: false);

  /// Reads the part of the file between [from] and [to] and keeps what it runs.
  void read(int from, int to) {
    var statement = from; // where the statement that is being read begins
    var first = -1; // and its first letter
    // enough of the code to know the statement, and no more: a file may hold thousands of texts
    String part(int start, int end) => _code.sublist(start, end).join();
    // a text or a body from [start] to [end], kept when the file runs it
    void inside(int start, int end, {required bool body}) {
      final head = first < 0 ? '' : part(first, start < first + 80 ? start : first + 80);
      if (body && _routine.hasMatch(head)) return;
      if (body && _block.hasMatch(head)) return read(start, end);
      if (_execute.hasMatch(part(start - 80 < statement ? statement : start - 80, start)) && _writes.hasMatch(sql.substring(start, end))) {
        _executed.add((from: start, to: end));
        read(start, end);
      }
    }

    var i = from;
    while (i < to) {
      final c = sql[i];
      if (sql.startsWith('--', i)) {
        final end = sql.indexOf('\n', i);
        final stop = end < 0 || end > to ? to : end;
        if (_reason.hasMatch(sql.substring(i, stop))) _reasons.add(i);
        i = stop;
      } else if (sql.startsWith('/*', i)) {
        i = _afterComment(i, to);
      } else if (c == "'") {
        final end = _endOfText(i, to);
        inside(i + 1, end, body: false);
        i = end + 1;
      } else if (c == r'$' && !(i > from && RegExp(r'\w').hasMatch(sql[i - 1])) && _tag.matchAsPrefix(sql, i) != null) {
        final tag = _tag.matchAsPrefix(sql, i)!.group(0)!;
        final found = sql.indexOf(tag, i + tag.length);
        final end = found < 0 ? to : found;
        inside(i + tag.length, end, body: true);
        i = end + tag.length;
      } else {
        _code[i] = c;
        if (first < 0 && c.trim().isNotEmpty) first = i;
        i++;
        if (c == ';') {
          statement = i;
          first = -1;
        }
      }
    }
  }

  /// The place after the comment that begins at [at]; one may stand inside another.
  int _afterComment(int at, int to) {
    var depth = 0;
    for (var i = at; i < to; i++) {
      if (sql.startsWith('/*', i)) {
        depth++;
        i++;
      } else if (sql.startsWith('*/', i)) {
        depth--;
        i++;
        if (depth == 0) return i + 1;
      }
    }
    return to;
  }

  /// The place of the quote that ends the text beginning at [at]; a doubled one is part of it, and one behind a backslash in `E'…'`.
  int _endOfText(int at, int to) {
    final escapes = at > 0 && RegExp(r'(?:^|\W)[eE]$').hasMatch(sql.substring(at < 2 ? 0 : at - 2, at));
    for (var i = at + 1; i < to; i++) {
      if (escapes && sql[i] == r'\') {
        i++;
      } else if (sql[i] == "'") {
        if (i + 1 < to && sql[i + 1] == "'") {
          i++;
        } else {
          return i;
        }
      }
    }
    return to;
  }

  /// Whether the place [at] stands in a text that an `execute` runs.
  bool isExecuted(int at) => _executed.any((e) => e.from <= at && at < e.to);

  /// Whether a comment of the statement at [at] says why it may be refused: above it, or in it. What stands behind the end of the
  /// statement before, on the same line, belongs to neither.
  bool hasReason(int at) {
    var from = code.lastIndexOf(';', at) + 1;
    final lineEnd = code.indexOf('\n', from);
    if (from > 0 && lineEnd >= 0 && lineEnd < at && code.substring(from, lineEnd).trim().isEmpty) from = lineEnd;
    final next = code.indexOf(';', at);
    return _reasons.any((r) => r >= from && (next < 0 || r < next));
  }
}
