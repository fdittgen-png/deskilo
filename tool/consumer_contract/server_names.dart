// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names the extraction of a contract takes from the tree it reads: the
// functions and tables its migrations create, and the constants its app spells
// shared names in.

/// The names the server defines, read from its migrations: a call through
/// a helper (`_call(fn, params)`) is attributed to every string in its file
/// that names one of them.
class ServerNames {
  ServerNames(this.functions, this.tables);
  final Set<String> functions;
  final Set<String> tables;

  static final _fn = RegExp(
    r'create\s+(?:or\s+replace\s+)?function\s+public\.([a-z0-9_]+)\s*\(',
    caseSensitive: false,
  );
  static final _rel = RegExp(
    r'create\s+(?:or\s+replace\s+)?(?:materialized\s+)?(?:table|view)\s+(?:if\s+not\s+exists\s+)?public\.([a-z0-9_]+)',
    caseSensitive: false,
  );

  /// Reads every `create function public.x` and `create table|view
  /// public.x` from [migrations] (the SQL of each file).
  factory ServerNames.fromMigrations(Iterable<String> migrations) {
    final fns = <String>{};
    final rels = <String>{};
    for (final sql in migrations) {
      fns.addAll(_fn.allMatches(sql).map((m) => m.group(1)!.toLowerCase()));
      rels.addAll(_rel.allMatches(sql).map((m) => m.group(1)!.toLowerCase()));
    }
    return ServerNames(fns, rels);
  }
}

/// The names an app spells once, in constants (`ServerRpc.exportMyData` ->
/// `export_my_data`): the text of its `lib/core/data/server_names.dart`.
class SharedNames {
  SharedNames(String source)
    : _byConstant = {
        for (final m in RegExp(r"static const (\w+) = '([^']+)';").allMatches(source)) m.group(1)!: m.group(2)!,
      };
  final Map<String, String> _byConstant;

  static final _constant = RegExp(r'^Server(?:Rpc|Table|Bucket)\.(\w+)$');

  /// The name the expression [source] stands for; null for anything else.
  String? operator [](String source) => _byConstant[_constant.firstMatch(source)?.group(1)];
}
