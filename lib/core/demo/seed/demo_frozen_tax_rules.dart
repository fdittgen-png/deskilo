// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dated tax rules the server names in an issued invoice's legal snapshot,
// for the Demo's own invoices.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../demo_workspace_context.dart' show demoTaxReference;

/// The snapshot's `tax_rules` of an invoice issued in [country] on [issuedOn],
/// read from the Demo's reference as the server reads its own; empty when that
/// names no issuing rule for the day. No rate is split: the Demo's French
/// rates are each one tax.
Map<String, Object?> demoFrozenTaxRules(String country, DateTime issuedOn) {
  final day = isoDay(issuedOn);
  final gate = demoTaxReference().on(day).lookup(TaxDomain.issuingGate, country, 'gate');
  if (gate == null) return const {};
  return {
    'tax_rules': {
      'gate': {
        'on': day,
        'rule': {
          'id': gate.id,
          'country': gate.country,
          'key': gate.key,
          'valid_from': gate.validFrom,
          'valid_to': gate.validTo,
        },
      },
      'components': {'on': day, 'rules': const <Object?>[]},
    },
  };
}
