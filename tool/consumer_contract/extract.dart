// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3731 (K4) — what an app calls on its installation: the functions it calls
// with the parameter names it sends, and the columns it reads and writes on
// each table. Extracted from the source by its syntax alone (no resolution),
// so the same code reads a release tag's tree and today's.
//
// A call whose function or table name is not a string literal cannot be
// read from the syntax. Its file names it instead, in a comment on the call
// or the line above it:
//   // consumer-contract: fn_one, fn_two
// An unnamed one is listed in [ConsumerContract.unresolved], and the lint
// fails on it, so a call never leaves the contract silently.
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import 'answers.dart';
import 'server_names.dart';

export 'server_names.dart';

/// One function the app calls, and the parameter names each call site
/// sends. A call whose map the syntax cannot read adds no set: for it only
/// the function's existence is claimed.
class CalledFunction {
  CalledFunction(this.name);
  final String name;

  /// One entry per distinct parameter set a call site sends, sorted and
  /// joined: each must be accepted by some definition on its own.
  final Set<String> callSets = {};

  /// Records one call site that sends [keys] (null: unreadable).
  void sends(Set<String>? keys) {
    if (keys != null) callSets.add((keys.toList()..sort()).join(','));
  }

  /// Every parameter name any call site sends.
  Set<String> get params => {
    for (final s in callSets)
      if (s.isNotEmpty) ...s.split(','),
  };

  /// The app reads an installation without this function as an answer
  /// (`isMissingFunction` beside the call): its absence breaks nothing.
  bool get optional => calls > 0 && calls == tolerant;
  int calls = 0;
  int tolerant = 0;

  /// `path:offset` of each place the source calls it from.
  final Set<String> sites = {};
}

/// One table or view the app reads or writes, and the columns it names.
/// A `select('*')` adds no column; the columns named elsewhere still count.
class TouchedTable {
  TouchedTable(this.name);
  final String name;
  final Set<String> columns = {};

  /// #4677 -- where each column is first named (`path:line`), so a lint can point at it.
  final Map<String, String> sites = {};

  /// #5918 -- the columns a question reads (selected, compared or ordered by) with where each is first read; `*` is a
  /// question for every column. What an insert or an update names is not among them: writing is another right.
  final Map<String, String> reads = {};
}

class ConsumerContract {
  final Map<String, CalledFunction> functions = {};

  /// The functions every call of which tolerates their absence.
  Iterable<String> get optional =>
      functions.values.where((f) => f.optional).map((f) => f.name);
  final Map<String, TouchedTable> tables = {};

  /// `path:line` of a call whose name is not a literal and that no
  /// `consumer-contract:` comment names.
  final List<String> unresolved = [];

  /// `path:offset` of every `rpc(…)` in the source.
  final Set<String> rpcCalls = {};

  /// The functions a comment names, by the `path:offset` of the call.
  final Map<String, List<String>> declaredAt = {};

  /// The names each answer is read by; null when nobody asked for them.
  AnswerBook? answers;

  /// The JSON the repository commits: sorted, so a diff shows a change.
  Map<String, Object?> toJson({String? source}) => {
    'format': 'deskilo.consumer-contract',
    'version': answers == null ? 1 : 2,
    'source': ?source,
    'functions': {
      for (final f
          in (functions.values.toList()
            ..sort((a, b) => a.name.compareTo(b.name))))
        f.name: [
          for (final s in (f.callSets.toList()..sort()))
            [if (s.isNotEmpty) ...s.split(',')],
        ],
    },
    'optional': (optional.toList()..sort()),
    'tables': {
      for (final t
          in (tables.values.toList()..sort((a, b) => a.name.compareTo(b.name))))
        t.name: (t.columns.toList()..sort()),
    },
    ...?answers?.toJson(),
  };
}

final _declared = RegExp(r'consumer-contract:\s*([a-z0-9_,\s]+)');

/// Adds what [source] (the file at [path]) calls to [into].
void extractInto(
  ConsumerContract into,
  String path,
  String source, {
  ServerNames? server,
  SharedNames? shared,
  CompilationUnit? parsed,
}) {
  final unit = parsed ?? parseString(content: source, throwIfDiagnostics: false).unit;
  final lines = source.split('\n');
  final collector = _Collector(into, path, lines, unit.lineInfo.getLocation, shared);
  unit.accept(collector);
  if (collector.pendingRpc.isEmpty && collector.pendingFrom.isEmpty) return;
  // A call whose name the syntax does not show: the names this file spells
  // that the server defines are what it calls.
  final literals = _Literals();
  unit.accept(literals);
  var fnFound = false;
  var relFound = false;
  for (final lit in literals.found) {
    final v = lit.value;
    if (collector.pendingRpc.isNotEmpty &&
        (server?.functions.contains(v) ?? false)) {
      fnFound = true;
      final f = into.functions.putIfAbsent(v, () => CalledFunction(v))
        ..calls += 1
        ..sites.add('$path:${lit.offset}');
      // `_call('fn', {'p_a': ..})`: the map beside the name is its params.
      final parent = lit.parent;
      final map = parent is ArgumentList
          ? parent.arguments
                .where((a) => a is! NamedArgument || a.name.lexeme == 'params')
                .map((a) => a.argumentExpression)
                .whereType<SetOrMapLiteral>()
                .firstOrNull
          : null;
      f.sends(map == null ? null : collector.literalKeys(map));
    }
    if (collector.pendingFrom.isNotEmpty &&
        (server?.tables.contains(v) ?? false)) {
      relFound = true;
      into.tables.putIfAbsent(v, () => TouchedTable(v));
    }
  }
  if (!fnFound) into.unresolved.addAll(collector.pendingRpc);
  if (!relFound) into.unresolved.addAll(collector.pendingFrom);
}

class _Literals extends RecursiveAstVisitor<void> {
  final found = <SimpleStringLiteral>[];
  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) => found.add(node);
}

class _Collector extends RecursiveAstVisitor<void> {
  _Collector(this.into, this.path, this.lines, this.locate, this.shared);
  final SharedNames? shared;
  final ConsumerContract into;
  final String path;
  final List<String> lines;
  final dynamic Function(int) locate;

  /// `path:line` of calls whose name the syntax does not show, resolved
  /// after the visit (see [extractInto]).
  final pendingRpc = <String>[];
  final pendingFrom = <String>[];

  int _line(AstNode n) => (locate(n.offset) as dynamic).lineNumber as int;

  /// Names declared by a `consumer-contract:` comment on the call's first
  /// line or the line above it.
  List<String>? _declaredAt(AstNode n) {
    final line = _line(n);
    for (final i in [line - 1, line - 2]) {
      if (i < 0 || i >= lines.length) continue;
      final m = _declared.firstMatch(lines[i]);
      if (m != null) {
        return m
            .group(1)!
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
      }
    }
    return null;
  }

  /// A public-network operation spec names its server object in a named
  /// argument (`rpc: 'fn'`, `relation: 'view'`); its call sites read
  /// `spec.rpc!` / `spec.relation!`, which [_bySpec] accepts.
  @override
  void visitNamedArgument(NamedArgument node) {
    final e = node.argumentExpression;
    if (e is SimpleStringLiteral) {
      switch (node.name.lexeme) {
        case 'rpc':
          into.functions.putIfAbsent(e.value, () => CalledFunction(e.value))
            .calls += 1;
        case 'relation':
          into.tables.putIfAbsent(e.value, () => TouchedTable(e.value));
      }
    }
    super.visitNamedArgument(node);
  }

  /// Whether the function around [node] reads a missing function as an
  /// answer: it names `isMissingFunction`.
  static bool _toleratesAbsence(AstNode node) {
    AstNode? up = node.parent;
    while (up != null && up is! FunctionBody) {
      up = up.parent;
    }
    return up != null && up.toSource().contains('isMissingFunction');
  }

  static bool _bySpec(Expression e) =>
      RegExp(r'\.(rpc|relation)!?$').hasMatch(e.toSource());

  @override
  void visitMethodInvocation(MethodInvocation node) {
    switch (node.methodName.name) {
      case 'rpc':
        into.rpcCalls.add('$path:${node.offset}');
        _rpc(node);
      // #4401 -- the stock data layer calls through `StockRpc(client).run('fn', params)`
      // (and `.object` / `.list`): the function is named by the first argument, the params
      // are the second, positional.
      case 'run' || 'object' || 'list' when _isStockRpc(node):
        _rpc(node);
      case 'from':
        _from(node);
    }
    super.visitMethodInvocation(node);
  }

  static bool _isStockRpc(MethodInvocation node) =>
      (node.target?.toSource() ?? '').startsWith('StockRpc(');

  void _rpc(MethodInvocation node) {
    // the helper itself passes its caller's name on: its callers are what the contract reads (#4401)
    if (path.endsWith('features/stock/data/stock_rpc.dart')) return;
    final args = node.argumentList.arguments;
    if (args.isEmpty) return;
    final first = args.first.argumentExpression;
    final literal = first is StringLiteral
        ? first.stringValue
        : shared?[first.toSource()];
    final names = literal != null ? [literal] : _declaredAt(node);
    if (names == null) {
      if (!_bySpec(first)) pendingRpc.add('$path:${_line(node)}');
      return;
    }
    // `params:` of the client; a helper of our own (`StockRpc.run`, a function
    // handed in as `rpc`) takes them as its second argument.
    final params = [
      for (final a in args)
        if (a is NamedArgument && a.name.lexeme == 'params') a.argumentExpression,
      if (args.length > 1 && args[1] is! NamedArgument) args[1].argumentExpression,
    ].firstOrNull;
    final tolerant = _toleratesAbsence(node);
    final site = '$path:${literal == null ? node.offset : first.offset}';
    if (literal == null) into.declaredAt[site] = names;
    for (final name in names) {
      final f = into.functions.putIfAbsent(name, () => CalledFunction(name));
      f.calls++;
      f.sites.add(site);
      if (tolerant) f.tolerant++;
      f.sends(params == null ? <String>{} : literalKeys(params));
    }
  }

  void _from(MethodInvocation node) {
    // Only a Supabase query builder: `x.from('t')` with one string argument,
    // never `Stream.from`, `List.from` or similar constructors' calls.
    final target = node.target;
    if (target is SimpleIdentifier && RegExp(r'^[A-Z]').hasMatch(target.name)) {
      return;
    }
    // Storage buckets (`client.storage.from('b')`) are not tables.
    if (target != null && target.toSource().endsWith('storage')) return;
    final args = node.argumentList.arguments;
    if (args.length != 1) return;
    final first = args.first.argumentExpression;
    final constant = shared?[first.toSource()];
    final names = first is SimpleStringLiteral
        ? [first.value]
        : constant != null
        ? [constant]
        : first is StringLiteral
        ? null
        : _declaredAt(node);
    if (names == null) {
      if (first is! StringLiteral && !_bySpec(first)) {
        pendingFrom.add('$path:${_line(node)}');
      }
      return;
    }
    final tables = [
      for (final n in names) into.tables.putIfAbsent(n, () => TouchedTable(n)),
    ];
    // Walk up the chain: from('t').select('a,b').eq('c', ...) ...
    AstNode? up = node.parent;
    while (up is MethodInvocation || up is PropertyAccess) {
      if (up is MethodInvocation) _chained(up, tables);
      up = up?.parent;
    }
  }

  void _chained(MethodInvocation call, List<TouchedTable> tables) {
    final args = [
      for (final a in call.argumentList.arguments)
        if (a is! NamedArgument) a.argumentExpression,
    ];
    final name = call.methodName.name;
    void add(Iterable<String> cols, {bool read = true}) {
      for (final t in tables) {
        t.columns.addAll(cols);
        for (final c in cols) {
          t.sites.putIfAbsent(c, () => '$path:${_line(call)}');
          if (read) t.reads.putIfAbsent(c, () => '$path:${_line(call)}');
        }
      }
    }

    // A select string may be split over adjacent literals; an interpolated
    // one names only its literal parts' plain columns.
    String? text(Expression? e) => e is StringLiteral
        ? e.stringValue ??
              (e is StringInterpolation
                  ? e.elements
                        .whereType<InterpolationString>()
                        .map((s) => s.value)
                        .join(' ')
                  : null)
        : null;
    switch (name) {
      case 'select':
        final s = args.isEmpty ? '*' : text(args.first);
        final named = s == null ? const <String>{} : selectColumns(s);
        add(named ?? const {});
        if (named == null) {
          for (final t in tables) {
            t.reads.putIfAbsent('*', () => '$path:${_line(call)}');
          }
        }
      case 'insert' || 'update' || 'upsert':
        final first = args.firstOrNull;
        if (first != null) add(literalKeys(first) ?? const [], read: false);
        for (final a
            in call.argumentList.arguments.whereType<NamedArgument>()) {
          final s = text(a.argumentExpression);
          if (a.name.lexeme == 'onConflict' && s != null) {
            add(s.split(',').map((c) => c.trim()).where(_isColumn));
          }
        }
      case 'match':
        final first = args.firstOrNull;
        if (first != null) add(literalKeys(first) ?? const []);
      case 'eq' ||
          'neq' ||
          'gt' ||
          'gte' ||
          'lt' ||
          'lte' ||
          'isFilter' ||
          'filter' ||
          'textSearch' ||
          'inFilter' ||
          'order' ||
          'like' ||
          'ilike' ||
          'contains':
        final first = args.firstOrNull;
        // #4677 -- `order('unit', referencedTable: 'item_units')` names a column of the embedded table, not this one.
        final embedded = call.argumentList.arguments.whereType<NamedArgument>().any(
          (a) => a.name.lexeme == 'referencedTable' || a.name.lexeme == 'foreignTable',
        );
        if (!embedded && first is SimpleStringLiteral && _isColumn(first.value)) {
          add([first.value]);
        }
    }
  }

  /// String keys of a map literal (also inside a list literal of maps), or
  /// null when the syntax does not show them.
  Set<String>? literalKeys(Expression e) {
    if (e is SetOrMapLiteral) {
      final keys = <String>{};
      for (final el in e.elements) {
        if (el is MapLiteralEntry && el.key is SimpleStringLiteral) {
          keys.add((el.key as SimpleStringLiteral).value);
        } else if (el is MapLiteralEntry) {
          return null;
        }
        // Spreads and ifs: keep the literal keys, the rest is unknown.
        if (el is SpreadElement) return null;
        if (el is IfElement) {
          final inner = el.thenElement;
          if (inner is MapLiteralEntry && inner.key is SimpleStringLiteral) {
            keys.add((inner.key as SimpleStringLiteral).value);
          }
        }
      }
      return keys;
    }
    if (e is ListLiteral) {
      final keys = <String>{};
      for (final el in e.elements) {
        if (el is! Expression) return null;
        final k = literalKeys(el);
        if (k == null) return null;
        keys.addAll(k);
      }
      return keys;
    }
    return null;
  }
}

bool _isColumn(String s) => RegExp(r'^[a-z_][a-z0-9_]*$').hasMatch(s);

/// The plain columns a PostgREST select string names, or null when it
/// selects `*`. Embedded resources (`rel(...)`) are skipped; an alias
/// (`label:col`) and a cast (`col::text`) name `col`.
Set<String>? selectColumns(String select) {
  final cols = <String>{};
  var depth = 0;
  final buf = StringBuffer();
  void flush() {
    var part = buf.toString().trim();
    buf.clear();
    if (part.isEmpty) return;
    if (part.contains('(')) return; // an embedded resource
    if (part.contains(':') && !part.contains('::')) {
      part = part.substring(part.indexOf(':') + 1);
    }
    part = part.split('::').first.split('->').first.trim();
    if (part == '*') {
      cols.add('*');
      return;
    }
    if (_isColumn(part)) cols.add(part);
  }

  for (final ch in select.split('')) {
    if (ch == '(') depth++;
    if (ch == ')') depth--;
    if (ch == ',' && depth == 0) {
      flush();
    } else {
      buf.write(ch);
    }
  }
  flush();
  return cols.contains('*') ? null : cols;
}
