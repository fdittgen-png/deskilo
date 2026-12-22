// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The surface manifest: every place a page opens a surface (a task, a sheet, a dialog, a menu, a picker, a kit field
// that opens one), each mapped to the route or the surface that reaches it, the access that route asks, the features
// named on the way, the record a walk has to seed, a locale and a stable test key. The parent of a launch site is found
// by walking up the index from the declaration the call is written in to the nearest route builder, shell or surface
// that names it. Where that walk ends without one, the row says "unresolved" with the reason: the walks of the flows
// settle those by opening the app, never by a guess here.
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

import '../../test/lint/route_reachability.dart' show routesOf;
import '../nested_surfaces/scan.dart'
    show appDeclarations, libSources, surfaceLaunchers;
import 'index.dart';

/// Where the manifest is checked in, from the repository root.
const manifestPath = 'test/fixtures/surface_manifest.json';

/// The command that writes it, printed by every failure.
const manifestCommand = 'dart run tool/build_surface_manifest.dart';

/// The locale every row is walked in first; the other four are the breakpoint and label checks' business.
const _locale = 'en';

/// One row of the manifest: a launch site, resolved or not, or excluded with its reason.
class SurfaceRow {
  SurfaceRow(this.site, this.key);

  final LaunchSite site;
  final String key;
  List<String> parents = const [];
  String? unresolved;
  String? excluded;
  Set<String> routes = const {};
  Set<String> features = const {};
  String seed = 'none';

  /// A key a widget test can give the surface it opens: the row's key without its punctuation.
  String get testKey =>
      'surface.${key.replaceFirst('lib/', '').replaceAll('.dart', '').replaceAll(RegExp(r'[^\w#>.]+'), '.')}';

  /// How the launch is reached: its own callback, or else the callbacks and shortcuts that name the method it is in.
  String trigger = 'code';

  /// What kind of surface the launcher opens.
  String get kind => switch (site.launcher) {
    'showTask' || 'showLongTask' || 'showTaskSurface' => 'task',
    'showAppFormSheet' || 'showScopedFormSheet' || 'showAppSheet' => 'sheet',
    'showAppDialog' => 'dialog',
    'showChoiceMenu' || 'showMenu' => 'menu',
    'showAppDatePicker' ||
    'showAppDateRangePicker' ||
    'showAppTimePicker' => 'picker',
    'openFile' ||
    'openFiles' ||
    'getSaveLocation' ||
    'getDirectoryPath' ||
    'filePickerProvider' => 'file picker',
    'openModal' => 'modal gate',
    final l when site.trigger == 'inline' => 'kit widget ($l)',
    final l => 'kit opener ($l)',
  };

  Map<String, Object?> toJson() => {
    'key': key,
    'file': site.path,
    'where': site.where,
    'launcher': site.launcher,
    if (excluded != null)
      'excluded': excluded
    else ...{
      'kind': kind,
      'builds': ?site.builds,
      'trigger': trigger,
      'parent': unresolved ?? parents,
      'routes': routes.toList()..sort(),
      'features': features.toList()..sort(),
      'seed': seed,
      'locale': _locale,
      'testKey': testKey,
    },
  };
}

/// What a route asks before it opens, as the route table and the access table say it.
typedef RouteFacts = ({
  String routeClass,
  String role,
  List<String> permissions,
  List<String> features,
  String seed,
});

/// The whole manifest of [root]: its rows and the facts of each route they name.
({List<SurfaceRow> rows, Map<String, RouteFacts> routes}) buildManifest(
  String root,
) {
  final sources = {
    for (final p in libSources(root)) p: File('$root/$p').readAsStringSync(),
  };
  final constants = routesOf(sources['lib/core/navigation/routes.dart'] ?? '')
      .constants;
  final rules = readRouteRules(sources['lib/app/route_classes.dart'] ?? '');
  final widgets = appDeclarations(sources);
  final index = indexSources(
    sources,
    constants,
    rulePatterns: rules.keys.toSet(),
    isWidget: (name, path) => name.startsWith('_')
        ? (widgets.private[path]?.contains(name) ?? false)
        : widgets.public.contains(name),
  );
  final rows = resolveRows(index);
  final named = {for (final r in rows) ...r.routes};
  final access = readRoutePermissions(
    sources['lib/app/route_access.dart'] ?? '',
  );
  return (
    rows: rows,
    routes: {
      for (final p in named.toList()..sort())
        p: routeFacts(p, index.routes, rules, access),
    },
  );
}

/// The rows of [index]: keyed, excluded where the call is the kit's own, and resolved to their parents.
List<SurfaceRow> resolveRows(SurfaceIndex index) {
  final seen = <String, int>{};
  final rows = <SurfaceRow>[];
  for (final s in index.sites) {
    final base = '${s.path}::${s.where}::${s.launcher}>${s.builds ?? '-'}';
    final n = seen[base] = (seen[base] ?? 0) + 1;
    final reached = index.memberTriggers['${s.path}::${s.where}']?.toList();
    rows.add(
      SurfaceRow(s, n == 1 ? base : '$base#$n')
        ..trigger = s.trigger != 'code' || reached == null
            ? s.trigger
            : ((reached..sort()).join(', ')),
    );
  }
  final users = <String, Set<String>>{};
  for (final MapEntry(key: owner, value: used) in index.uses.entries) {
    for (final d in used) {
      (users[d] ??= {}).add(owner);
    }
  }
  final kit = {...surfaceLaunchers, ...extraLaunchers, ...index.kitLaunchers};
  for (final r in rows) {
    final top = r.site.topMember;
    // The kit's launchers open their surface inside their own body: that call is the kit, and every place that
    // calls the launcher is a row of its own.
    if (r.site.path.startsWith('lib/core/') &&
        top != null &&
        kit.contains(top)) {
      r.excluded =
          'inside the kit\'s `$top`: each place that calls or builds it is a row of its own';
      continue;
    }
    if (r.site.nestedIn != null) {
      r.parents = ['nested in ${rows[r.site.nestedIn!].key}'];
      continue;
    }
    final walk = _walkUp(r.site.owner!, users, index, rows);
    if (walk.parents.isEmpty) {
      final ends = walk.roots
          .map((d) => '`${d.substring(d.indexOf('::') + 2)}`')
          .take(3)
          .join(', ');
      r.unresolved =
          'unresolved: the uses of `${_name(r.site.owner!)}` end at $ends, which no route, shell or '
          'surface builds by name (a provider, a registry or a callback)';
    } else {
      r.parents = walk.parents.toList()..sort();
    }
  }
  for (final r in rows) {
    if (r.excluded != null) continue;
    r.routes = _routesOf(r, rows, {});
    r.features = {...r.site.features, ..._nestedFeatures(r, rows)};
  }
  return rows;
}

String _name(String decl) => decl.substring(decl.indexOf('::') + 2);

/// The nearest routes, shells and surfaces above [start]: up through the declarations that name it, stopping at each
/// declaration a route builder, a shell or a surface names. `main` is the app around every page.
({Set<String> parents, List<String> roots}) _walkUp(
  String start,
  Map<String, Set<String>> users,
  SurfaceIndex index,
  List<SurfaceRow> rows,
) {
  final parents = <String>{};
  final roots = <String>[];
  final seen = {start};
  final queue = [start];
  while (queue.isNotEmpty) {
    final d = queue.removeAt(0);
    if (_name(d) == 'main') {
      parents.add('app');
      continue;
    }
    final owners = users[d] ?? const <String>{};
    final direct = [
      for (final o in owners)
        if (o.startsWith('route:'))
          _routeName(index.routes[int.parse(o.substring(6))])
        else if (o.startsWith('site:'))
          'nested in ${rows[int.parse(o.substring(5))].key}',
    ];
    if (direct.isNotEmpty) {
      parents.addAll(direct);
      continue;
    }
    final up = [
      for (final o in owners)
        if (o.startsWith('decl:') && o.substring(5) != d) o.substring(5),
    ]..sort();
    if (up.isEmpty) roots.add(d);
    for (final u in up) {
      if (seen.add(u)) queue.add(u);
    }
  }
  return (parents: parents, roots: roots..sort());
}

String _routeName(RouteNode route) => route.shell ? 'shell' : route.path;

/// The routes a row is walked from: its own, or those of the surface it is nested in.
Set<String> _routesOf(SurfaceRow r, List<SurfaceRow> rows, Set<String> seen) {
  if (!seen.add(r.key)) return {};
  return {
    for (final p in r.parents)
      if (p.startsWith('nested in '))
        ..._routesOf(
          rows.firstWhere((o) => o.key == p.substring('nested in '.length)),
          rows,
          seen,
        )
      else
        p,
  };
}

/// The features named around the surfaces a row is nested in: a walk switches those on as well.
Set<String> _nestedFeatures(SurfaceRow r, List<SurfaceRow> rows) {
  final out = <String>{};
  for (var at = r.site.nestedIn; at != null; at = rows[at].site.nestedIn) {
    out.addAll(rows[at].site.features);
  }
  return out;
}

/// Whether a route [pattern] of the table matches [path], a parameter matching any one non-empty segment.
bool patternMatches(String pattern, String path) {
  final want = pattern.split('/');
  final have = path.split('/');
  if (want.length != have.length) return false;
  for (var i = 0; i < want.length; i++) {
    if (want[i].startsWith(':') ? have[i].isEmpty : want[i] != have[i]) {
      return false;
    }
  }
  return true;
}

/// The route table of route_classes.dart: pattern -> its class (`workspace`, `publicEntry`, ...).
Map<String, String> readRouteRules(String code) {
  final unit = parseString(content: code, throwIfDiagnostics: false).unit;
  final consts = <String, String>{};
  for (final d in unit.declarations.whereType<TopLevelVariableDeclaration>()) {
    for (final v in d.variables.variables) {
      if (v.initializer case SimpleStringLiteral(:final value)) {
        consts[v.name.lexeme] = value;
      }
    }
  }
  final out = <String, String>{};
  for (final d in unit.declarations.whereType<TopLevelVariableDeclaration>()) {
    final v = d.variables.variables.first;
    if (v.name.lexeme != 'routeRules' || v.initializer is! ListLiteral) {
      continue;
    }
    for (final e in (v.initializer! as ListLiteral).elements) {
      final args = switch (e) {
        MethodInvocation(:final argumentList) => argumentList.arguments,
        InstanceCreationExpression(:final argumentList) =>
          argumentList.arguments,
        _ => null,
      };
      if (args == null || args.length < 2) continue;
      final pattern = switch (args[0].argumentExpression) {
        SimpleStringLiteral(:final value) => value,
        SimpleIdentifier(:final name) => consts[name],
        _ => null,
      };
      final kind = args[1].argumentExpression;
      if (pattern != null && kind is PrefixedIdentifier) {
        out[pattern] = kind.identifier.name;
      }
    }
  }
  return out;
}

/// The access table of route_access.dart, in its order: pattern -> the permissions of which any opens it.
List<(String, Set<String>)> readRoutePermissions(String code) {
  final unit = parseString(content: code, throwIfDiagnostics: false).unit;
  for (final d in unit.declarations.whereType<TopLevelVariableDeclaration>()) {
    final v = d.variables.variables.first;
    if (v.name.lexeme != 'routePermissions' ||
        v.initializer is! SetOrMapLiteral) {
      continue;
    }
    return [
      for (final e
          in (v.initializer! as SetOrMapLiteral).elements
              .whereType<MapLiteralEntry>())
        if (e.key case SimpleStringLiteral(:final value))
          (
            value,
            switch (e.value) {
              final SetOrMapLiteral set => {
                for (final p in set.elements.whereType<PrefixedIdentifier>())
                  p.identifier.name,
              },
              // A named set (`accountingPageRights`) is written as its name: the table defines it elsewhere.
              final other => {'the set ${other.toSource()}'},
            },
          ),
    ];
  }
  return const [];
}

/// What [path] asks: its class from the route table, the permissions of the access table's first match and of its
/// guard, the features its guard names, and the record a walk seeds for each parameter.
RouteFacts routeFacts(
  String path,
  List<RouteNode> routes,
  Map<String, String> rules,
  List<(String, Set<String>)> access,
) {
  if (path == 'shell' || path == 'app') {
    return (
      routeClass: path == 'shell' ? 'workspace' : 'any',
      role: path == 'shell'
          ? 'any member: the desk around every page of the shell'
          : 'anyone: the app around every page',
      permissions: const [],
      features: const [],
      seed: 'none',
    );
  }
  if (path.startsWith('?')) {
    return (
      routeClass:
          'unresolved: the path is `${path.substring(1)}`, not a constant',
      role: 'unresolved: the route is not known',
      permissions: const [],
      features: const [],
      seed: 'unresolved',
    );
  }
  final rule =
      rules.entries.where((e) => e.key == path).firstOrNull ??
      rules.entries.where((e) => patternMatches(e.key, path)).firstOrNull;
  final routeClass = rule?.value ?? 'unresolved: no RouteRule matches';
  final granted =
      access.where((e) => patternMatches(e.$1, path)).firstOrNull?.$2 ??
      const <String>{};
  final mine = routes.where((r) => r.path == path);
  final permissions = {
    ...granted,
    for (final r in mine) ...r.permissions,
  }.toList()..sort();
  final features = {for (final r in mine) ...r.features}.toList()..sort();
  final params = [
    for (final s in path.split('/'))
      if (s.startsWith(':')) s,
  ];
  return (
    routeClass: routeClass,
    role: switch (routeClass) {
      'publicEntry' => 'anyone, signed out included',
      'nativeAccount' => 'a signed-in account',
      'operator' => 'the instance operator',
      'workspace' when permissions.isEmpty => 'any member of the workspace',
      'workspace' => 'a member holding any of the permissions',
      _ => 'unresolved: no RouteRule matches',
    },
    permissions: permissions,
    features: features,
    seed: params.isEmpty ? 'none' : 'a record for ${params.join(', ')}',
  );
}

/// The manifest as written: one route and one row per line, so a change reads as the lines it changes.
String encodeManifest(List<SurfaceRow> rows, Map<String, RouteFacts> routes) {
  final sorted = [...rows]..sort((a, b) => a.key.compareTo(b.key));
  final excluded = rows.where((r) => r.excluded != null).length;
  final unresolved = rows.where((r) => r.unresolved != null).length;
  final counts = {
    'rows': rows.length,
    'resolved': rows.length - excluded - unresolved,
    'unresolved': unresolved,
    'excluded': excluded,
  };
  final routeLines = [
    for (final MapEntry(:key, value: f) in routes.entries)
      '    ${jsonEncode(key)}: ${jsonEncode({'class': f.routeClass, 'role': f.role, 'permissions': f.permissions, 'features': f.features, 'seed': f.seed})}',
  ];
  return '{\n'
      '  "generatedBy": ${jsonEncode(manifestCommand)},\n'
      '  "counts": ${jsonEncode(counts)},\n'
      '  "routes": {\n${routeLines.join(',\n')}\n  },\n'
      '  "surfaces": [\n${sorted.map((r) => '    ${jsonEncode(r.toJson())}').join(',\n')}\n  ]\n'
      '}\n';
}

/// The keys of the checked-in manifest under [root], or null when there is none.
Set<String>? readManifestKeys(String root) {
  final file = File('$root/$manifestPath');
  if (!file.existsSync()) return null;
  final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  return {
    for (final r
        in (json['surfaces']! as List<Object?>).cast<Map<String, Object?>>())
      r['key']! as String,
  };
}

/// What is wrong between the launch sites found and the manifest's rows: a site without a row, a row without a site.
List<String> manifestProblems(Iterable<String> found, Set<String> manifest) {
  final have = found.toSet();
  return [
    for (final k in have.difference(manifest).toList()..sort())
      '$k: a launch site the manifest does not list -- run `$manifestCommand` and check its row (parent, routes, '
          'features); a call that only forwards to a surface goes into the kit (lib/core) so its row is excluded',
    for (final k in manifest.difference(have).toList()..sort())
      '$k: a row of the manifest with no launch site -- run `$manifestCommand` to drop it',
  ];
}
