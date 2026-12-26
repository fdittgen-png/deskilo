// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3707 (C6 §1) -- the dependency grammar ADR 0054 allows, checked on the parsed schema, not on source text: a
// feature has one optional parent (`requires`), a level needs levels of other processes all together (a list of
// {process, level}), an addition needs one level of its own process and may name one feature that stands in for that
// level (`or_feature`, ADR 0054 §4: the door tablet's sessions). Anything else -- a second parent, an open alternative
// ("any of"), an operator the schema does not have, a target nobody declares, a cycle -- is refused with the path of
// the declaration. A later operator arrives with its first real producer, its resolver and its fixtures together
// (ADR 0054, "Supported dependency grammar").
import 'dart:convert';

/// Where a refusal points the reader.
const grammarDecision = 'ADR 0054, "Supported dependency grammar"';

/// Keys that would state an alternative prerequisite, whatever their spelling.
const _alternativeKeys = {
  'anyOf',
  'oneOf',
  'any',
  'or',
  'either',
  'alternatives',
  'any_of',
  'one_of',
};

/// What the checker found: the refusals, and the longest chains it measured.
class GrammarReport {
  GrammarReport(
    this.problems, {
    required this.featureDepth,
    required this.levelDepth,
  });

  /// One line per refused declaration: its path, then why.
  final List<String> problems;

  /// The longest `requires` chain, in links.
  final int featureDepth;

  /// The longest chain of level needs, in links.
  final int levelDepth;
}

/// The JSON a migration carries for `setup_level_catalogue()`, read back from the statement the generator prints.
Map<String, Object?> catalogueOfStatement(String statement) {
  const open = r'$json$';
  final start = statement.indexOf(open);
  final end = statement.indexOf(open, start + open.length);
  if (start < 0 || end < 0) {
    throw const FormatException('no catalogue in the statement');
  }
  return jsonDecode(statement.substring(start + open.length, end))
      as Map<String, Object?>;
}

/// Checks [features] (each `{feature, requires}`) and the level [catalogue] (the generated JSON) against the grammar.
GrammarReport checkDependencySchema({
  required List<Map<String, Object?>> features,
  required Map<String, Object?> catalogue,
}) {
  final problems = <String>[];
  final parents = _features(features, problems);
  final levels = _levels(catalogue, problems);
  _additions(catalogue, levels, parents.keys.toSet(), problems);
  return GrammarReport(
    problems,
    featureDepth: _depth(
      parents.map((k, v) => MapEntry(k, [?v])),
      'feature',
      problems,
    ),
    levelDepth: _depth(levels, 'level', problems),
  );
}

void _refuseKeys(
  String path,
  Map<String, Object?> node,
  Set<String> allowed,
  List<String> problems,
) {
  for (final key in node.keys) {
    if (allowed.contains(key)) continue;
    problems.add(
      _alternativeKeys.contains(key)
          ? '$path.$key: an alternative prerequisite is not in the dependency grammar ($grammarDecision)'
          : '$path.$key: unknown dependency operator ($grammarDecision)',
    );
  }
}

Map<String, String?> _features(
  List<Map<String, Object?>> features,
  List<String> problems,
) {
  final parents = <String, String?>{};
  for (final entry in features) {
    final key = entry['feature'];
    if (key is! String) {
      problems.add('features: a declaration without its feature key');
      continue;
    }
    final path = 'feature $key';
    _refuseKeys(path, entry, const {'feature', 'requires'}, problems);
    switch (entry['requires']) {
      case null:
        parents[key] = null;
      case final String parent:
        parents[key] = parent;
      case List<Object?>():
        problems.add(
          '$path.requires: a second parent is not in the dependency grammar ($grammarDecision)',
        );
      case final Map<String, Object?> node:
        _refuseKeys('$path.requires', node, const {}, problems);
      default:
        problems.add(
          '$path.requires: neither a feature key nor nothing ($grammarDecision)',
        );
    }
  }
  for (final MapEntry(:key, :value) in parents.entries) {
    if (value != null && !parents.containsKey(value)) {
      problems.add('feature $key.requires: unknown target "$value"');
    }
  }
  return parents;
}

/// Each level by `process.level`, with the levels it needs.
Map<String, List<String>> _levels(
  Map<String, Object?> catalogue,
  List<String> problems,
) {
  final levels = <String, List<String>>{};
  final declared = <String, List<Object?>>{};
  for (final process
      in (catalogue['processes'] as List<Object?>? ?? const [])) {
    final node = process! as Map<String, Object?>;
    declared[node['process']! as String] =
        node['levels'] as List<Object?>? ?? const [];
  }
  final known = {
    for (final MapEntry(key: process, value: list) in declared.entries)
      for (final level in list)
        '$process.${(level! as Map<String, Object?>)['level']}',
  };
  for (final MapEntry(key: process, value: list) in declared.entries) {
    for (final raw in list) {
      final level = raw! as Map<String, Object?>;
      final id = '$process.${level['level']}';
      final path = 'level $id';
      // `ends` is no dependency: the features no level switches on yet, which a lower level only switches off
      _refuseKeys(path, level, const {'level', 'features', 'ends', 'needs'}, problems);
      final needs = <String>[];
      switch (level['needs']) {
        case null:
          break;
        case final List<Object?> list:
          for (final (i, need) in list.indexed) {
            if (need is! Map<String, Object?>) {
              problems.add(
                '$path.needs[$i]: a need is one {process, level} ($grammarDecision)',
              );
              continue;
            }
            _refuseKeys('$path.needs[$i]', need, const {
              'process',
              'level',
            }, problems);
            if (need['process'] case final String p) {
              final target = '$p.${need['level']}';
              known.contains(target)
                  ? needs.add(target)
                  : problems.add('$path.needs[$i]: unknown target "$target"');
            }
          }
        case final Map<String, Object?> node:
          _refuseKeys('$path.needs', node, const {}, problems);
        default:
          problems.add(
            '$path.needs: needs are a list of {process, level} ($grammarDecision)',
          );
      }
      levels[id] = needs;
    }
  }
  return levels;
}

void _additions(
  Map<String, Object?> catalogue,
  Map<String, List<String>> levels,
  Set<String> features,
  List<String> problems,
) {
  for (final raw in (catalogue['additions'] as List<Object?>? ?? const [])) {
    final addition = raw! as Map<String, Object?>;
    final path = 'addition ${addition['addition']}';
    _refuseKeys(path, addition, const {
      'addition',
      'process',
      'needs',
      'or_feature',
      // no dependency: it only tells a quick start to leave the addition out where no places are booked
      'for_places',
      'features',
    }, problems);
    // the one bounded alternative (ADR 0054 §4): a single known feature standing in for the level, never a list
    switch (addition['or_feature']) {
      case null:
        break;
      case final String f:
        if (!features.contains(f)) {
          problems.add('$path.or_feature: unknown target "$f"');
        }
      default:
        problems.add(
          '$path.or_feature: one feature stands in for the level, no more ($grammarDecision)',
        );
    }
    switch (addition['needs']) {
      case final String level:
        if (!levels.containsKey('${addition['process']}.$level')) {
          problems.add(
            '$path.needs: unknown target "${addition['process']}.$level"',
          );
        }
      case final Map<String, Object?> node:
        _refuseKeys('$path.needs', node, const {}, problems);
      default:
        problems.add(
          '$path.needs: an addition needs one level of its own process ($grammarDecision)',
        );
    }
    for (final f in (addition['features'] as List<Object?>? ?? const [])) {
      if (!features.contains(f)) {
        problems.add('$path.features: unknown target "$f"');
      }
    }
  }
}

/// The longest chain through [edges]; a cycle is a refusal naming where it closes.
int _depth(
  Map<String, List<String>> edges,
  String kind,
  List<String> problems,
) {
  final memo = <String, int>{};
  final onPath = <String>{};
  int walk(String node) {
    if (memo[node] case final known?) return known;
    if (!onPath.add(node)) {
      problems.add('$kind $node: a cycle closes here');
      return 0;
    }
    var longest = 0;
    for (final next in edges[node] ?? const <String>[]) {
      if (!edges.containsKey(next)) continue;
      final d = 1 + walk(next);
      if (d > longest) longest = d;
    }
    onPath.remove(node);
    return memo[node] = longest;
  }

  var deepest = 0;
  for (final node in edges.keys) {
    final d = walk(node);
    if (d > deepest) deepest = d;
  }
  return deepest;
}
