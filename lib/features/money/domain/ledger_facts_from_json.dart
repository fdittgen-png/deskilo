// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an entry of a customer's account says about itself, as the server stored it beside its text.

/// The facts the server writes under [kind]: the [number] of the document the entry came from, the [invoice] a payment at
/// the till paid, and the [note] somebody wrote, '' when there is none.
typedef LedgerFacts = ({String kind, String number, String? invoice, String note});

/// The facts in [json], or null where there are none, or they are of a version or a shape this app does not know.
LedgerFacts? ledgerFactsFromJson(Map<String, Object?>? json) {
  if (json == null || json['version'] != 1) return null;
  final values = json['values'];
  final kind = json['kind'];
  if (values is! Map || kind is! String) return null;
  final number = values['number'];
  if (number is! String || number.isEmpty) return null;
  final invoice = values['invoice'];
  final note = values['note'];
  return (kind: kind, number: number, invoice: invoice is String ? invoice : null, note: note is String ? note : '');
}
