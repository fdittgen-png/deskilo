// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3707 (C6 §4) -- the coverage engine against fixtures whose counts are fixed here, not recomputed by the code under
// test: the feasible targets come from the model, duplicates add nothing, conflict inputs stay targets, an input that
// cannot exist is refused.
import 'package:flutter_test/flutter_test.dart';

import '../../tool/configuration_coverage/coverage.dart';

const _bool = ['false', 'true'];

/// Four Boolean factors that must all have the same value.
CoverageModel _equal() => CoverageModel(
  factors: [
    for (final n in ['a', 'b', 'c', 'd']) Factor(n, _bool),
  ],
  admissible: (row) => row.values.toSet().length == 1,
);

/// Three independent Boolean factors; x and y both on must be refused with a conflict.
CoverageModel _withConflicts() => CoverageModel(
  factors: [
    for (final n in ['x', 'y', 'z']) Factor(n, _bool),
  ],
  conflict: (row) => row['x'] == 'true' && row['y'] == 'true',
);

CoverageRow _all(String value) => {
  for (final n in ['a', 'b', 'c', 'd']) n: value,
};

void main() {
  group('an independent oracle: four factors that must agree', () {
    test('two admissible rows, eight feasible 3-way targets out of 32', () {
      final report = measure(_equal(), [_all('false'), _all('true')]);
      expect(report.raw, 32);
      expect(report.feasible, hasLength(8));
      expect(report.infeasible, 24);
      expect(report.covered, hasLength(8));
      expect(report.complete, isTrue);
    });

    test(
      'the all-false row alone covers 4 of 8, and a duplicate of it still 4',
      () {
        final once = measure(_equal(), [_all('false')]);
        expect((once.covered.length, once.feasible.length), (4, 8));
        expect(once.complete, isFalse);
        final twice = measure(_equal(), [_all('false'), _all('false')]);
        expect((twice.covered.length, twice.feasible.length), (4, 8));
        expect(twice.missing, hasLength(4));
      },
    );

    test('a row the model cannot represent is refused, not counted', () {
      final report = measure(_equal(), [
        _all('false'),
        {..._all('false'), 'd': 'true'},
      ]);
      expect(report.refusedRows, hasLength(1));
      expect(report.covered, hasLength(4));
      expect(report.complete, isFalse);
    });

    test('the generator covers it in the two rows, in a fixed order', () {
      final rows = generate(_equal());
      expect(rows, [_all('false'), _all('true')]);
      expect(measure(_equal(), rows).complete, isTrue);
    });
  });

  group('conflict inputs stay targets', () {
    test('all eight 3-way targets remain, and leaving out the two conflicts reports 6 of 8', () {
      final model = _withConflicts();
      final withoutConflicts = [
        for (final row in model.allInputs())
          if (!model.conflict(row)) row,
      ];
      final report = measure(model, withoutConflicts);
      expect(report.feasible, hasLength(8));
      expect((report.covered.length, report.feasible.length), (6, 8));
      expect(report.complete, isFalse);
    });

    test('running them asserts the conflict the configurator must answer', () {
      final model = _withConflicts();
      final rows = generate(model);
      expect(measure(model, rows).complete, isTrue);
      expect(
        [
          for (final row in rows)
            if (model.conflict(row)) row,
        ],
        [
          {'x': 'true', 'y': 'true', 'z': 'false'},
          {'x': 'true', 'y': 'true', 'z': 'true'},
        ],
      );
    });

    test('a value no factor has is refused', () {
      final report = measure(_withConflicts(), [
        {'x': 'maybe', 'y': 'false', 'z': 'false'},
      ]);
      expect(report.refusedRows, hasLength(1));
      expect(report.covered, isEmpty);
    });
  });

  group('a model that completes a target itself', () {
    CoverageModel completedBy(CoverageRow? Function(CoverageRow fixed) extend) =>
        CoverageModel(factors: _equal().factors, admissible: _equal().admissible, extend: extend);

    test('finds the same eight of 32 targets as trying every input', () {
      final model = completedBy((fixed) => fixed.values.toSet().length == 1 ? _all(fixed.values.first) : null);
      final report = measure(model, generate(model));
      expect((report.raw, report.feasibleCount, report.complete), (32, 8, true));
      expect(report.feasible, measure(_equal(), const []).feasible);
    });

    test('with a row that is no input of the target is refused, never counted', () {
      expect(() => measure(completedBy((_) => _all('false')), const []), throwsStateError);
      expect(() => measure(completedBy((fixed) => {..._all('false'), ...fixed}), const []), throwsStateError);
    });
  });

  test('a model without an admissible input fails and says so', () {
    final model = CoverageModel(
      factors: [
        for (final n in ['a', 'b', 'c']) Factor(n, _bool),
      ],
      admissible: (_) => false,
    );
    final report = measure(model, generate(model));
    expect(report.feasible, isEmpty);
    expect(report.complete, isFalse);
    expect(report.describe(), contains('the model has no admissible input'));
  });

  test('the report says a covering set is no proof above its strength', () {
    expect(
      measure(_equal(), [_all('false')]).describe().last,
      'a covering set of strength 3 is no proof for combinations of more than 3 factors',
    );
  });
}
