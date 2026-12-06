// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4658 -- a rate switched off is kept for the documents that name it, and is otherwise not a rate in force.
import 'package:deskilo/features/money/domain/vat_rates_in_force.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const standard = VatRate(
    id: 'v-20',
    label: 'Standard',
    percent: 20,
    isDefault: true,
  );
  const old = VatRate(
    id: 'v-19',
    label: 'Old standard',
    percent: 19.6,
    active: false,
  );
  const reduced = VatRate(id: 'v-10', label: 'Reduced', percent: 10);

  test('only the rates switched on are in force, in their order', () {
    expect([standard, old, reduced].inForce, [standard, reduced]);
    expect(
      [old].inForce,
      isEmpty,
      reason: 'a business whose only rate is switched off has none in force',
    );
  });

  test('a line that already charges a switched-off rate keeps it on offer', () {
    expect([standard, old, reduced].inForceOr(['v-19', null]), [
      standard,
      old,
      reduced,
    ]);
    expect([standard, old, reduced].inForceOr(const []), [standard, reduced]);
  });
}
