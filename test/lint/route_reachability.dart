// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4673 -- the menu's reach, read from the sources: which routes a menu entry opens, which pages link to a route, and
// the walk from the menu through the parents a route table names. Pure Dart over strings, so the cases that prove the
// rule can fail are written as small sources.

/// A route of the table, as the walk reads it.
typedef ReachRoute = ({String pattern, String? place, String? openedFrom});

/// The index of the bracket closing the one at [open] in [src], strings and line comments skipped.
int closingOf(String src, int open) {
  var depth = 0;
  String? quote;
  for (var i = open; i < src.length; i++) {
    final c = src[i];
    if (quote != null) {
      if (c == r'\') {
        i++;
      } else if (c == quote) {
        quote = null;
      }
      continue;
    }
    if (c == "'" || c == '"') {
      quote = c;
    } else if (src.startsWith('//', i)) {
      final end = src.indexOf('\n', i);
      if (end < 0) return src.length;
      i = end;
    } else if ('([{'.contains(c)) {
      depth++;
    } else if (')]}'.contains(c)) {
      depth--;
      if (depth == 0) return i;
    }
  }
  return src.length;
}

/// The bodies of every `name(` call in [src], between its brackets.
Iterable<String> callBodies(String src, String name) sync* {
  for (final m in RegExp('\\b$name\\(').allMatches(src)) {
    final open = m.end - 1;
    yield src.substring(open + 1, closingOf(src, open));
  }
}

/// The paths `Routes` names: its constants (`static const x = '/p'`) and the prefix each of its functions builds
/// (`static String x(String id) => '/p/$id'` gives `/p/`).
({Map<String, String> constants, Map<String, String> builders}) routesOf(
  String routesSource,
) {
  final constants = {
    for (final m in RegExp(
      r"static const (\w+)\s*=\s*'([^'$]+)'",
    ).allMatches(routesSource))
      m.group(1)!: m.group(2)!,
  };
  final builders = <String, String>{};
  for (final m in RegExp(
    r'static String (\w+)\([^)]*\)\s*=>\s*([^;]+);',
  ).allMatches(routesSource)) {
    final body = m.group(2)!.trim();
    final literal = RegExp(r"^'([^'$]*)").firstMatch(body);
    if (literal != null) {
      builders[m.group(1)!] = literal.group(1)!;
      continue;
    }
    // A builder filling in a constant's parameters (`tillLayout.replaceFirst(':tillId', id)`) makes that constant.
    for (final c in constants.entries) {
      if (c.value.contains(':') && RegExp('\\b${c.key}\\b').hasMatch(body)) {
        builders[m.group(1)!] = prefixOf(c.value);
      }
    }
  }
  return (constants: constants, builders: builders);
}

/// The path an expression of a menu entry opens, when it names one: a literal, a `Routes` constant, a branch, or a
/// top-level constant of [names].
String? pathOf(
  String expression,
  Map<String, String> routeConstants,
  Map<String, String> names,
  List<String> roots,
  Map<String, int> branches,
) {
  final e = expression.trim();
  final literal = RegExp(r"^'([^'$?]+)").firstMatch(e);
  if (literal != null) return literal.group(1);
  final constant = RegExp(r'^Routes\.(\w+)$').firstMatch(e);
  if (constant != null) return routeConstants[constant.group(1)];
  final branch = RegExp(r'^ShellBranch\.(\w+)$').firstMatch(e);
  if (branch != null) {
    final index = branches[branch.group(1)];
    return index == null || index >= roots.length ? null : roots[index];
  }
  return names[e];
}

/// The routes each menu entry opens, by key: what its `route:`, `go(`, `push(` or `onBranch(` names. An entry whose
/// target is a value computed by a function (`final target = f(...)`) opens every route [functionTargets] gives for
/// that function.
Map<String, Set<String>> menuTargets(
  Iterable<String> entrySources, {
  required Map<String, String> routeConstants,
  required Map<String, String> names,
  required List<String> roots,
  required Map<String, int> branches,
  required Set<String> Function(String function) functionTargets,
}) {
  final targets = <String, Set<String>>{};
  for (final src in entrySources) {
    // A local maker of entries (`DrawerEntry page(String key, …, String route) => DrawerEntry(…)`): each call names
    // its key first and the route among its arguments.
    for (final maker in RegExp(r'DrawerEntry (\w+)\(').allMatches(src)) {
      for (final call in callBodies(src, maker.group(1)!)) {
        final args = argumentsOf(call);
        final key = args.isEmpty
            ? null
            : RegExp(r"^'([a-z0-9-]+)'$").firstMatch(args.first)?.group(1);
        if (key == null) continue;
        for (final a in args.skip(1)) {
          final path = pathOf(a, routeConstants, names, roots, branches);
          if (path != null) {
            (targets[key] ??= {}).add(path.split('?').first);
            break;
          }
        }
      }
    }
    for (final body in callBodies(src, 'DrawerEntry')) {
      final key = RegExp(r"^\s*'([a-z0-9-]+)'").firstMatch(body)?.group(1);
      if (key == null) continue;
      for (final pattern in [
        r'route:\s*([^,\n)]+)',
        r'\bgo\(\s*([^,\n)]+)',
        r'\bpush\(\s*([^,\n)]+)',
        r'onBranch\(\s*([^,\n)]+)',
      ]) {
        final expression = RegExp(pattern).firstMatch(body)?.group(1);
        if (expression == null) continue;
        final path = pathOf(expression, routeConstants, names, roots, branches);
        if (path != null) {
          (targets[key] ??= {}).add(path.split('?').first);
          break;
        }
        // the target itself, or the route of the page a function names (`members.route`)
        final variable = expression.trim().split('.').first;
        final computed = RegExp(
          'final ${RegExp.escape(variable)}\\s*=\\s*(\\w+)\\(',
        ).firstMatch(src);
        if (computed != null) {
          (targets[key] ??= {}).addAll(functionTargets(computed.group(1)!));
          break;
        }
      }
    }
  }
  return targets;
}

/// The top-level arguments of a call's [body], split at its commas.
List<String> argumentsOf(String body) {
  final parts = <String>[];
  var start = 0;
  var i = 0;
  while (i < body.length) {
    final c = body[i];
    if ('([{'.contains(c)) {
      i = closingOf(body, i) + 1;
      continue;
    }
    if (c == "'" || c == '"') {
      final end = body.indexOf(c, i + 1);
      i = end < 0 ? body.length : end + 1;
      continue;
    }
    if (c == ',') {
      parts.add(body.substring(start, i).trim());
      start = i + 1;
    }
    i++;
  }
  final last = body.substring(start).trim();
  if (last.isNotEmpty) parts.add(last);
  return parts;
}

/// The literal prefix of [pattern] up to its first parameter: `/stock/where/:itemId` gives `/stock/where/`.
String prefixOf(String pattern) {
  final at = pattern.indexOf(':');
  return at < 0 ? pattern : pattern.substring(0, at);
}

/// Whether [text] links to [pattern]: its literal (whole, with a query, or as the prefix of a path built with a
/// parameter), a `Routes` constant or builder that makes it, or a top-level constant of [names] holding it.
bool linksTo(
  String text,
  String pattern, {
  required Map<String, String> routeConstants,
  required Map<String, String> routeBuilders,
  required Map<String, String> names,
}) {
  final hasParameter = pattern.contains(':');
  final prefix = prefixOf(pattern);
  final literals = hasParameter
      ? ["'$prefix", '"$prefix']
      : ["'$pattern'", "'$pattern?", '"$pattern"', "'$pattern/\$"];
  if (literals.any(text.contains)) return true;
  final members = [
    if (!hasParameter)
      for (final e in routeConstants.entries)
        if (e.value == pattern) e.key,
    if (hasParameter)
      for (final e in routeBuilders.entries)
        if (e.value == prefix) e.key,
  ];
  if (members.any((m) => RegExp('\\bRoutes\\.$m\\b').hasMatch(text))) {
    return true;
  }
  final held = [
    for (final e in names.entries)
      if (e.value == pattern) e.key,
  ];
  return held.any(
    (n) =>
        RegExp('\\b$n\\b').hasMatch(text) &&
        !RegExp('\\b$n\\s*=').hasMatch(text),
  );
}

/// The parents of [route] the walk may follow when no menu entry opens it: its `openedFrom:`, else the list it is a
/// detail of (`/x/:id` under `/x`), else the routes the entry of its place opens.
List<String> parentsOf(
  ReachRoute route,
  Set<String> patterns,
  Map<String, Set<String>> menu,
) {
  if (route.openedFrom case final parent?) return [parent];
  final list = route.pattern.replaceFirst(RegExp(r'/:\w+$'), '');
  if (list != route.pattern && patterns.contains(list)) return [list];
  return [...?menu[route.place]]..sort();
}

/// What is wrong with the reach of [routes]: each route the menu does not open must be opened from a reachable parent
/// that some page links it from ([linked]); a route the menu opens declares as its place an entry that opens it.
/// [groups] are the group ids whose entries a route may be placed on as a whole (`reporting`), with their entry keys.
List<String> reachProblems(
  List<ReachRoute> routes, {
  required Map<String, Set<String>> menu,
  required bool Function(String pattern) linked,
  Map<String, Set<String>> groups = const {},
}) {
  final byPattern = {for (final r in routes) r.pattern: r};
  final opens = <String, Set<String>>{};
  for (final e in menu.entries) {
    for (final t in e.value) {
      (opens[t] ??= {}).add(e.key);
    }
  }
  final problems = <String>[];
  final reached = <String, bool>{};
  bool reach(String pattern, Set<String> seen) {
    if (reached[pattern] case final known?) return known;
    if (opens.containsKey(pattern)) return reached[pattern] = true;
    final route = byPattern[pattern];
    if (route == null || !seen.add(pattern)) return false;
    final ok = parentsOf(route, byPattern.keys.toSet(), menu).any((parent) {
      final nested =
          pattern.startsWith('$parent/:') && route.openedFrom == null;
      return parent != pattern &&
          (nested || linked(pattern)) &&
          reach(parent, {...seen});
    });
    return reached[pattern] = ok;
  }

  for (final r in routes) {
    final entries = opens[r.pattern];
    if (entries != null) {
      final place = r.place;
      final onGroup =
          place != null &&
          (groups[place]?.intersection(entries).isNotEmpty ?? false);
      // A place naming another entry still leads there when that entry's page links it.
      final placeLeads =
          place != null &&
          (menu[place] ?? const {}).isNotEmpty &&
          linked(r.pattern);
      if (place != null &&
          !entries.contains(place) &&
          !onGroup &&
          !placeLeads) {
        problems.add(
          '${r.pattern}: placed on $place, but the menu opens it from ${(entries.toList()..sort()).join(', ')}',
        );
      }
      continue;
    }
    if (!reach(r.pattern, {})) {
      final parents = parentsOf(r, byPattern.keys.toSet(), menu);
      final parent = parents.join(' or ');
      problems.add(
        parents.isEmpty
            ? '${r.pattern}: no menu entry opens it and it names no parent -- add a menu entry, or openedFrom:'
            : '${r.pattern}: no menu entry opens it, and it is not reached from $parent -- add a menu entry, a link on '
                  'that page, or openedFrom: the page that links it',
      );
    }
  }
  return problems;
}
