// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3707 (C6 §4) -- covering a configuration space from a written model, and saying how much of it a set of rows
// covers. A model names its factors and their finite values, which complete inputs can exist at all (admissible) and
// which of those the configurator must refuse with an explicit conflict. A target is one value for each of
// [CoverageModel.strength] distinct factors; it is feasible when at least one admissible complete input extends it.
// The feasible targets are computed from the model alone, never from the rows, so a generator cannot reach 100 % by
// leaving the hard tuples out. Conflict inputs are admissible and stay targets; an input that cannot exist is refused,
// never counted. Rows are generated in a fixed order: no randomness, no minimal covering array, no general solver.
import 'dart:typed_data';

/// One factor of the space and its finite values.
class Factor {
  const Factor(this.name, this.values);
  final String name;
  final List<String> values;
}

/// One complete input: a value for every factor, by factor name.
typedef CoverageRow = Map<String, String>;

/// The written model of a configuration space.
class CoverageModel {
  CoverageModel({
    required this.factors,
    bool Function(CoverageRow row)? admissible,
    bool Function(CoverageRow row)? conflict,
    this.extend,
    this.strength = 3,
  }) : admissible = admissible ?? _always,
       conflict = conflict ?? _never {
    if (strength < 1 || strength > factors.length) {
      throw ArgumentError.value(
        strength,
        'strength',
        'between 1 and the number of factors',
      );
    }
    _subsets = _pick(factors.length, strength);
    var offset = 0;
    for (final subset in _subsets) {
      _offsets.add(offset);
      offset += subset.fold(1, (p, i) => p * factors[i].values.length);
    }
    rawTargets = offset;
  }

  final List<Factor> factors;

  /// Whether the row can represent an input at all (structure, not outcome).
  final bool Function(CoverageRow row) admissible;

  /// Whether the configurator must refuse this admissible input with an explicit conflict.
  final bool Function(CoverageRow row) conflict;

  /// An admissible complete input that has the values of [fixed], or null when there is none. A model of many factors
  /// gives it, because the complete inputs double with every yes-or-no factor; without it every one of them is tried.
  final CoverageRow? Function(CoverageRow fixed)? extend;

  /// How many distinct factors one target fixes (default three).
  final int strength;

  /// How many targets there are before feasibility: per factor subset, the product of its value counts.
  late final int rawTargets;

  late final List<List<int>> _subsets;
  final List<int> _offsets = [];

  static bool _always(CoverageRow _) => true;
  static bool _never(CoverageRow _) => false;

  static List<List<int>> _pick(int n, int k) {
    final out = <List<int>>[];
    void pick(int from, List<int> chosen) {
      if (chosen.length == k) {
        out.add(List.of(chosen));
        return;
      }
      for (var i = from; i < n; i++) {
        pick(i + 1, [...chosen, i]);
      }
    }

    pick(0, []);
    return out;
  }

  /// Every complete input as value indexes, in the model's order (the first factor varies slowest).
  Iterable<List<int>> _allIndexes() sync* {
    final indexes = List.filled(factors.length, 0);
    while (true) {
      yield List.of(indexes);
      var i = factors.length - 1;
      while (i >= 0 && ++indexes[i] == factors[i].values.length) {
        indexes[i] = 0;
        i--;
      }
      if (i < 0) return;
    }
  }

  /// Every complete input, admissible or not, in the model's order.
  Iterable<CoverageRow> allInputs() => _allIndexes().map(_rowOf);

  CoverageRow _rowOf(List<int> indexes) => {
    for (final (i, f) in factors.indexed) f.name: f.values[indexes[i]],
  };

  /// The value indexes of [row], or null when a value is not one of its factor's.
  List<int>? _indexesOf(CoverageRow row) {
    if (row.length != factors.length) return null;
    final out = <int>[];
    for (final f in factors) {
      final i = f.values.indexOf(row[f.name] ?? '');
      if (i < 0) return null;
      out.add(i);
    }
    return out;
  }

  /// An admissible complete input with the values [fixed] (factor index -> value index), or null. What [extend] gives is
  /// checked: a row that is no input, or not one of [fixed], would count a target that cannot exist.
  List<int>? _extended(Map<int, int> fixed) {
    bool fits(List<int> indexes) =>
        fixed.entries.every((e) => indexes[e.key] == e.value) && admissible(_rowOf(indexes));
    final extend = this.extend;
    if (extend == null) {
      for (final candidate in _allIndexes()) {
        if (fits(candidate)) return candidate;
      }
      return null;
    }
    final row = extend({
      for (final MapEntry(key: i, value: v) in fixed.entries) factors[i].name: factors[i].values[v],
    });
    if (row == null) return null;
    final indexes = _indexesOf(row);
    if (indexes == null || !fits(indexes)) {
      throw StateError('the model completes a target with a row that is not an input of it: $row');
    }
    return indexes;
  }

  /// Whether the factors set so far (null: not yet) can still become an input. Only a model with [extend] can say it at
  /// every step; for the others the finished row is checked.
  bool _completes(List<int?> indexes) =>
      extend == null ||
      _extended({for (final (i, v) in indexes.indexed) i: ?v}) != null;

  int _code(int subset, List<int> indexes) {
    var code = 0;
    for (final i in _subsets[subset]) {
      code = code * factors[i].values.length + indexes[i];
    }
    return _offsets[subset] + code;
  }

  /// The ids of the targets an input covers.
  Iterable<int> _tuples(List<int> indexes) sync* {
    for (var s = 0; s < _subsets.length; s++) {
      yield _code(s, indexes);
    }
  }

  /// A target id as `factor=value|...`.
  String describeTarget(int id) {
    var s = _offsets.length - 1;
    while (_offsets[s] > id) {
      s--;
    }
    var code = id - _offsets[s];
    final parts = <String>[];
    for (final i in _subsets[s].reversed) {
      final n = factors[i].values.length;
      parts.insert(0, '${factors[i].name}=${factors[i].values[code % n]}');
      code ~/= n;
    }
    return parts.join('|');
  }

  /// The targets a row covers, as `factor=value|...`.
  Set<String> tuplesOf(CoverageRow row) => {
    for (final id in _tuples(
      _indexesOf(row) ??
          (throw ArgumentError.value(row, 'row', 'not an input')),
    ))
      describeTarget(id),
  };

  /// Whether [row] names a known value for every factor.
  bool wellFormed(CoverageRow row) => _indexesOf(row) != null;
}

/// What a set of rows covers of a model.
class CoverageReport {
  CoverageReport._(
    this._model,
    this._feasible,
    this._covered,
    this.refusedRows,
  );

  final CoverageModel _model;
  final Uint8List _feasible;
  final Uint8List _covered;

  /// Rows that cannot represent an input: refused, never counted.
  final List<CoverageRow> refusedRows;

  int get strength => _model.strength;
  int get raw => _model.rawTargets;

  Iterable<int> _ids(bool Function(int id) test) sync* {
    for (var id = 0; id < raw; id++) {
      if (test(id)) yield id;
    }
  }

  Set<String> _named(bool Function(int id) test) => {
    for (final id in _ids(test)) _model.describeTarget(id),
  };

  Set<String> get feasible => _named((id) => _feasible[id] == 1);
  Set<String> get covered => _named((id) => _covered[id] == 1);
  Set<String> get missing =>
      _named((id) => _feasible[id] == 1 && _covered[id] == 0);

  int get feasibleCount => _ids((id) => _feasible[id] == 1).length;
  int get coveredCount => _ids((id) => _covered[id] == 1).length;
  int get missingCount =>
      _ids((id) => _feasible[id] == 1 && _covered[id] == 0).length;
  int get infeasible => raw - feasibleCount;
  bool get complete =>
      feasibleCount > 0 && missingCount == 0 && refusedRows.isEmpty;

  /// The lines a run prints.
  List<String> describe({int examples = 5}) => [
    'strength $strength: raw $raw, infeasible $infeasible, feasible $feasibleCount, covered $coveredCount, '
        'missing $missingCount',
    if (feasibleCount == 0) 'the model has no admissible input',
    for (final row in refusedRows.take(examples))
      'refused row (not an input): $row',
    for (final id in _ids(
      (id) => _feasible[id] == 1 && _covered[id] == 0,
    ).take(examples))
      'missing: ${_model.describeTarget(id)}',
    'a covering set of strength $strength is no proof for combinations of more than $strength factors',
  ];
}

/// The feasible targets of [model] as a mark per target id: every target some admissible complete input extends.
/// Computed from the model alone.
Uint8List _feasibleOf(CoverageModel model) {
  final marks = Uint8List(model.rawTargets);
  if (model.extend != null) {
    for (var target = 0; target < model.rawTargets; target++) {
      if (model._extended(_fixedOf(model, target)) != null) marks[target] = 1;
    }
    return marks;
  }
  for (final indexes in model._allIndexes()) {
    if (!model.admissible(model._rowOf(indexes))) continue;
    for (final id in model._tuples(indexes)) {
      marks[id] = 1;
    }
  }
  return marks;
}

/// What [rows] cover of [model]. Duplicate rows add nothing; a row that is not an input is refused.
CoverageReport measure(CoverageModel model, Iterable<CoverageRow> rows) {
  final covered = Uint8List(model.rawTargets);
  final refused = <CoverageRow>[];
  for (final row in rows) {
    final indexes = model._indexesOf(row);
    if (indexes == null || !model.admissible(row)) {
      refused.add(row);
      continue;
    }
    for (final id in model._tuples(indexes)) {
      covered[id] = 1;
    }
  }
  return CoverageReport._(model, _feasibleOf(model), covered, refused);
}

/// Admissible rows covering every feasible target of [model], in a fixed order. For each target still uncovered (by
/// id), the row starts from the target's values and takes, factor by factor in model order, the value that covers the
/// most uncovered targets among the factors already set (the first of equals; none that leads to no input). A row the model does not admit is
/// replaced by an admissible input extending the target.
List<CoverageRow> generate(CoverageModel model) {
  final uncovered = _feasibleOf(model);
  final rows = <CoverageRow>[];
  final n = model.factors.length;
  for (var target = 0; target < model.rawTargets; target++) {
    if (uncovered[target] == 0) continue;
    final fixed = _fixedOf(model, target);
    final indexes = List<int?>.filled(n, null);
    fixed.forEach((i, v) => indexes[i] = v);
    for (var f = 0; f < n; f++) {
      if (indexes[f] != null) continue;
      var best = 0;
      var bestGain = -1;
      for (var v = 0; v < model.factors[f].values.length; v++) {
        indexes[f] = v;
        if (!model._completes(indexes)) continue;
        final gain = _gain(model, indexes, uncovered, f);
        if (gain > bestGain) {
          best = v;
          bestGain = gain;
        }
      }
      indexes[f] = best;
    }
    var row = [for (final i in indexes) i!];
    if (!model.admissible(model._rowOf(row))) {
      row = model._extended(fixed)!;
    }
    rows.add(model._rowOf(row));
    for (final id in model._tuples(row)) {
      uncovered[id] = 0;
    }
  }
  return rows;
}

/// The factor index -> value index a target fixes.
Map<int, int> _fixedOf(CoverageModel model, int target) {
  var s = model._offsets.length - 1;
  while (model._offsets[s] > target) {
    s--;
  }
  var code = target - model._offsets[s];
  final fixed = <int, int>{};
  for (final i in model._subsets[s].reversed) {
    final count = model.factors[i].values.length;
    fixed[i] = code % count;
    code ~/= count;
  }
  return fixed;
}

/// How many uncovered targets the subsets through [factor] cover once every factor they name is set.
int _gain(
  CoverageModel model,
  List<int?> indexes,
  Uint8List uncovered,
  int factor,
) {
  var gain = 0;
  for (var s = 0; s < model._subsets.length; s++) {
    final subset = model._subsets[s];
    if (!subset.contains(factor) || subset.any((i) => indexes[i] == null)) {
      continue;
    }
    if (uncovered[model._code(s, [for (final i in indexes) i ?? 0])] == 1) {
      gain++;
    }
  }
  return gain;
}
