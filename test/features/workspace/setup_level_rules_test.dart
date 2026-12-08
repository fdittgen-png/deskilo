// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of a level table, read over a small one: a level's rank, the features a choice turns on and off, what a
// choice lacks against the levels' needs, and the #3702 hold of a recomputed level at what a kept level needs.
import 'package:deskilo/features/workspace/domain/setup_level.dart';
import 'package:deskilo/features/workspace/domain/setup_level_rules.dart';
import 'package:deskilo/features/workspace/domain/setup_process.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

const _money = [
  SetupLevel('none', features: {}),
  SetupLevel('statements', features: {WorkspaceFeature.moneyTab}),
  SetupLevel('invoices', features: {WorkspaceFeature.invoicing}),
];
const _tax = [
  SetupLevel('none', features: {}),
  SetupLevel(
    'vat',
    features: {WorkspaceFeature.vatRateHistory},
    needs: {SetupProcess.money: 'invoices'},
  ),
];
const _rules = SetupLevelRules({
  SetupProcess.money: _money,
  SetupProcess.tax: _tax,
});

void main() {
  test('a level\'s rank, and -1 for one the process does not have', () {
    expect(_rules.rank(SetupProcess.money, 'invoices'), 2);
    expect(_rules.rank(SetupProcess.money, 'books'), -1);
  });

  test(
    'a choice turns its levels\' features on up to the level and off above it',
    () {
      final delta = _rules.featureDelta({SetupProcess.money: 'statements'});
      expect(delta.on, {WorkspaceFeature.moneyTab});
      expect(delta.off, {WorkspaceFeature.invoicing});
    },
  );

  test('a choice lacks what a reached level needs', () {
    expect(
      _rules.gaps({SetupProcess.money: 'statements', SetupProcess.tax: 'vat'}),
      ['tax.vat → money.invoices'],
    );
    expect(
      _rules.gaps({SetupProcess.money: 'invoices', SetupProcess.tax: 'vat'}),
      isEmpty,
    );
  });

  test(
    'a recomputed level is held at what a kept level needs, and says which',
    () {
      final r = _rules.holdRecomputedAtNeeds(
        {SetupProcess.money: 'none', SetupProcess.tax: 'vat'},
        {SetupProcess.money},
      );
      expect(r.vector[SetupProcess.money], 'invoices');
      expect(r.held[SetupProcess.money], (by: SetupProcess.tax, level: 'vat'));
      final kept = _rules.holdRecomputedAtNeeds({
        SetupProcess.money: 'none',
        SetupProcess.tax: 'vat',
      }, const {});
      expect(
        kept.vector[SetupProcess.money],
        'none',
        reason: 'a kept level is never raised',
      );
    },
  );
}
