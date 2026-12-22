// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one way a receipt of the Demo's till is issued: its state, its number and the document it prints are written
// together, as the server writes them in one transaction, so no issued receipt is ever without its document.
import '../demo_till_parts.dart';
import 'demo_till_domain.dart';
import 'demo_till_rules.dart';
import 'demo_till_setup.dart';
import 'demo_till_store.dart';

/// Issuing a receipt into the store that keeps the book and its documents.
extension DemoTillFinalize on DemoTillStore {
  /// Issues [receipt] at [at], under the next number unless it already has one, and stores the document it prints.
  ///
  /// [lines] are the document's lines where the sale priced them itself; otherwise they are read from the receipt, each at
  /// the tax rate it was sold at. [corrects] is the sale a correction takes back: the document cites it, and a till with a
  /// security module signs the amount as given back. [signedAt] is the time signed where it is not [at].
  void finalize(
    DemoTillSetup till,
    DemoTillReceipt receipt, {
    required DateTime at,
    List<Map<String, Object?>>? lines,
    DemoTillReceipt? corrects,
    DateTime? signedAt,
  }) {
    if (receipt.number.isEmpty) receipt.number = number();
    final totals = receipt.totals;
    final row = demoTillRowFor(till.country);
    final printed = lines ?? [for (final l in receipt.lines) _documentLine(till, this, l)];
    frozen[receipt.id] = {
      'version': 1,
      'number': receipt.number,
      'currency': till.currency,
      'price_basis': 'gross',
      'lines': printed,
      'totals': {
        'net_minor': '${totals.netMinor}',
        'tax_minor': '${totals.taxMinor}',
        'gross_minor': '${totals.grossMinor}',
        'currency': till.currency,
      },
      'tax_breakdown': demoTillBreakdown(demoTillRatesOf(printed)),
      'source': {'kind': 'counter', 'ref': ''},
      'financial_subject_id': (corrects ?? receipt).subjectId,
      'operation': {
        'country': till.country,
        'operation': 'issue_receipt',
        'regime': 'none',
        'specification': row?.specification,
        'specification_version': row?.version,
        'effective_from': row?.from,
        'adapter': 'counter_receipt_v1',
        'confirmed': false,
      },
      'corrects': corrects == null
          ? null
          : {'receipt_id': corrects.id, 'number': corrects.number, 'reason': receipt.reason},
      'tse': till.tse?.sign(
        number: receipt.number,
        at: signedAt ?? at,
        grossMinor: corrects == null ? totals.grossMinor : -totals.grossMinor,
        currency: till.currency,
      ),
    };
    receipt
      ..state = 'finalized'
      ..finalizedAt = at;
  }
}

/// The document's line for [line] of the book, at the rate it was sold at or else the till's own.
Map<String, Object?> _documentLine(DemoTillSetup till, DemoTillStore store, CounterBookLine line) {
  final rate = store.lineRates[line.id] ?? till.vatPercent;
  return demoTillFrozenLine(
    TillLine(itemId: '', name: line.label, quantity: line.quantity, unit: line.unit),
    line.grossMinor,
    demoTillTax(line.grossMinor, rate),
    vatPercent: rate,
    currency: till.currency,
  );
}
