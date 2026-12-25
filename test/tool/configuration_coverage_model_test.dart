// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3707 (C6 §4) -- the configuration space, covered at strength three from its written model
// (tool/configuration_coverage/model.dart), and every generated row evaluated with the app's pure functions.
import 'package:deskilo/features/workspace/domain/setup_addition.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/configuration_coverage/coverage.dart';
import '../../tool/configuration_coverage/model.dart';

void main() {
  test('the generated rows cover every feasible 3-way target of the model, and each evaluates as it should', () {
    final clock = Stopwatch()..start();
    final model = configurationModel();
    final rows = generate(model);
    final report = measure(model, rows);
    final generatedIn = clock.elapsedMilliseconds;
    // ignore: avoid_print
    for (final line in [
      'country classes: ${[for (final c in countryClasses()) '${c.representative.isEmpty ? 'unknown' : c.representative} '
            '(${c.standsFor.map((s) => s.isEmpty ? 'unknown' : s).join(', ')})'].join('; ')}',
      ...report.describe(),
      'rows: ${rows.length}, generated and measured in $generatedIn ms',
    ]) {
      // ignore: avoid_print
      print(line);
    }
    expect(report.complete, isTrue, reason: report.describe().join('\n'));

    for (final row in rows) {
      final result = evaluate(row);
      final where = '$row';
      expect(
        result.proposal.applicable,
        isTrue,
        reason: '$where: the kind names a feature the app does not know',
      );
      for (final f in result.effective) {
        expect(
          featureAvailableIn(featureManifest[f]!.availableIn, result.country),
          isTrue,
          reason: '$where: ${f.name} is effective where it is not offered',
        );
        for (final parent in requirementChain(f)) {
          expect(
            result.effective,
            contains(parent),
            reason: '$where: ${f.name} is effective without ${parent.name}',
          );
        }
      }
      for (final a in setupAdditions) {
        if (row['addition:${a.id}'] != 'yes') continue;
        for (final f in a.features) {
          // a country's own part of an addition (the French till journal) stays off elsewhere, with what hangs on it
          if ([f, ...requirementChain(f)].any((g) => !featureAvailableIn(featureManifest[g]!.availableIn, result.country))) {
            continue;
          }
          expect(
            result.effective,
            contains(f),
            reason: '$where: the addition ${a.id} did not switch ${f.name} on',
          );
        }
      }
    }
    // ignore: avoid_print
    print(
      'evaluated ${rows.length} rows in ${clock.elapsedMilliseconds - generatedIn} ms',
    );
  });

  test('the model reads its factors from the registries', () {
    final model = configurationModel();
    expect(
      [for (final f in model.factors) f.name],
      [
        'kind',
        'country',
        for (final a in setupAdditions) 'addition:${a.id}',
        'undecided',
      ],
    );
    expect(
      model.factors.first.values,
      containsAll(['coworking', 'freelancer', 'studio+salon']),
    );
  });

  test('a target is completed exactly when an input has its values: compared with trying every input', () {
    final whole = configurationModel();
    final factors = [
      Factor('kind', whole.factors.first.values.take(3).toList()),
      Factor('country', whole.factors[1].values.take(2).toList()),
      ...whole.factors.where((f) => f.name.startsWith('addition:')).take(4),
      whole.factors.last,
    ];
    final tried = CoverageModel(factors: factors, admissible: configurationAdmits);
    final completed = CoverageModel(
      factors: factors,
      admissible: configurationAdmits,
      extend: (fixed) => extendConfiguration(factors, fixed),
    );
    final feasible = measure(tried, const []).feasible;
    expect(feasible, isNotEmpty);
    expect(measure(tried, const []).infeasible, isPositive, reason: 'an undecided business with an addition');
    expect(measure(completed, const []).feasible, feasible);
    expect(measure(tried, generate(completed)).complete, isTrue);
  });

  test('an undecided business with an addition is not an input', () {
    final model = configurationModel();
    final row = {
      for (final f in model.factors) f.name: f.values.first,
      'addition:${setupAdditions.first.id}': 'yes',
      'undecided': 'yes',
    };
    expect(measure(model, [row]).refusedRows, [row]);
  });
}
