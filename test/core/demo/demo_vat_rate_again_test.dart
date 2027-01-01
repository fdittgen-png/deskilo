// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo keeps the VAT rates as the server does: a rate that is added again under the name, the percentage and the
// category it had is the row it was, so what holds it stays taxed; one that ended by law is history; one is the default.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _standard = VatRate(id: 'a', label: 'Standard', percent: 20, isDefault: true);
const _reduced = VatRate(id: 'b', label: 'Reduced', percent: 5.5, groupKey: 'reduced');

/// The same rates as somebody adds them: without an id.
const _standardAgain = VatRate(label: 'Standard', percent: 20, isDefault: true);
const _reducedAgain = VatRate(label: 'Reduced', percent: 5.5, groupKey: 'reduced');

void main() {
  late DemoMoney money;
  setUp(() => money = DemoMoney()..vatRates = const [_standard, _reduced]);

  Future<void> save(List<VatRate> rates) => money.taxReporting.setVatRates('ws-1', rates);
  Map<String, String> stored() => {for (final r in money.vatRates) r.id: '${r.label} ${r.percent}${r.isDefault ? '*' : ''}'};

  test('the default is removed and added again, in one save or in two', () async {
    await save([_reduced, _standardAgain]);
    expect(stored(), {'b': 'Reduced 5.5', 'a': 'Standard 20.0*'});
    await save([_reduced.copyWith(isDefault: true)]);
    expect(stored(), {'b': 'Reduced 5.5*'}, reason: 'a removed rate is not in use');
    await save([_reduced, _standardAgain]);
    expect(stored(), {'b': 'Reduced 5.5', 'a': 'Standard 20.0*'});
  });

  test('all rates are removed and the usual ones put back', () async {
    await save(const []);
    expect(money.vatRates, isEmpty);
    await save(const [_standardAgain, _reducedAgain]);
    expect(stored(), {'a': 'Standard 20.0*', 'b': 'Reduced 5.5'});
  });

  test('lowered by law and later raised to what it was: the old one stays ended, the new one is a rate of its own', () async {
    final ended = _standard.copyWith(validTo: '2020-07-01', isDefault: false);
    await save([ended, _reduced, const VatRate(label: 'Lowered', percent: 16, isDefault: true, validFrom: '2020-07-01', supersedesId: 'a')]);
    final lowered = money.vatRates.singleWhere((r) => r.label == 'Lowered');
    final back = VatRate(label: 'Standard', percent: 20, isDefault: true, validFrom: '2021-01-01', supersedesId: lowered.id);
    await save([ended, _reduced, lowered.copyWith(validTo: '2021-01-01', isDefault: false), back]);
    final raised = money.vatRates.singleWhere((r) => r.isDefault);
    expect((raised.label, raised.validFrom, raised.supersedesId), ('Standard', '2021-01-01', lowered.id));
    expect(money.vatRates.map((r) => r.id).toSet(), hasLength(4));

    // the one in force is found among the two of its name, and starts on the day it started
    await save([_reduced, _standardAgain]);
    expect(stored().keys, ['b', raised.id]);
    expect(money.vatRates.last.validFrom, '2021-01-01');
  });

  test('another category is another rate, two of one list stay two, and a new one never takes the id of a kept one', () async {
    await save(const [_standardAgain, VatRate(label: 'Standard', percent: 20), VatRate(label: 'Reduced', percent: 5.5, category: 'E')]);
    expect(stored().keys.first, 'a');
    expect(stored().keys, isNot(contains('b')));
    expect(money.vatRates.map((r) => r.id).toSet(), hasLength(3));
    final last = money.vatRates.last;
    await save([last.copyWith(isDefault: true), const VatRate(label: 'New', percent: 1), const VatRate(label: 'Newer', percent: 2)]);
    expect(money.vatRates.map((r) => r.id).toSet(), hasLength(3));
  });

  test('the rates of a business made in the Demo are found among its own', () async {
    await money.keepRatesOfCreated('made', const [_standardAgain]);
    final id = money.vatRatesOfCreated['made']!.single.id;
    await money.taxReporting.setVatRates('made', const []);
    await money.taxReporting.setVatRates('made', const [_standardAgain]);
    expect(money.vatRatesOfCreated['made']!.single.id, id);
    expect(stored(), {'a': 'Standard 20.0*', 'b': 'Reduced 5.5'}, reason: 'those beside it stay');
  });
}
