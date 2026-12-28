// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 A2 -- what a credit note of an issued standalone invoice may still
// take. The server decides (`issue_invoice_credit_note_v1`, 1043): this only
// offers what it would accept, from the invoice's lines less what the live
// credit notes of it already took. Quantities only; no amount is computed.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'commercial_deposit.dart';
import 'commercial_line_snapshot.dart';
import 'invoice.dart';

/// What an issued document says about how it was made.
extension InvoiceMadeAs on Invoice {
  /// Whether it was issued line by line, as an order's invoice is, and not for a member's month.
  bool get isStandalone => source == 'standalone';
}

/// One line of the invoice that can still be credited.
final class CreditableLine {
  const CreditableLine({
    required this.lineId,
    required this.line,
    required this.left,
  });

  /// The invoice line's own identity (`commercial.line_id`).
  final String lineId;

  /// The line as issued.
  final InvoiceLine line;

  /// What is left to credit: the issued quantity less the live credits.
  final ExactQuantity left;
}

/// The live credit notes of [invoice] among [invoices]: a voided one gives
/// back what it took.
List<Invoice> creditNotesOf(Invoice invoice, Iterable<Invoice> invoices) => [
  for (final i in invoices)
    if (i.creditOfInvoiceId == invoice.id && !i.isVoided) i,
];

/// The lines of [invoice] a credit note can still take, in the invoice's
/// order; empty when the invoice is not one a credit note corrects.
List<CreditableLine> creditableLines(
  Invoice invoice,
  Iterable<Invoice> invoices,
) {
  if (!invoice.isStandalone ||
      invoice.isVoided ||
      invoice.totalCents <= 0 ||
      invoice.creditOfInvoiceId != null) {
    return const [];
  }
  final taken = <String, ExactQuantity>{};
  for (final credit in creditNotesOf(invoice, invoices)) {
    for (final line in credit.lines) {
      if (line.commercial case final CommercialLineV1 c
          when c.creditsLineId.isNotEmpty) {
        final q = ExactQuantity.parse(c.quantity.text);
        taken[c.creditsLineId] =
            (taken[c.creditsLineId] ?? ExactQuantity.zero) + q;
      }
    }
  }
  return [
    for (final line in invoice.lines)
      if (line.commercial case final CommercialLineV1 c)
        if (ExactQuantity.parse(c.quantity.text) -
                (taken[c.lineId] ?? ExactQuantity.zero)
            case final left when left > ExactQuantity.zero)
          CreditableLine(lineId: c.lineId, line: line, left: left),
  ];
}

/// The ids of the [lines] that are credited together with [line], itself among
/// them: where a deposit kept its VAT rate, the two lines that restate the part
/// paid in advance and the line that takes the deposit off are one statement,
/// and the server credits them in one quantity or not at all. Every other line
/// stands for itself.
Set<String> creditedTogether(CreditableLine line, List<CreditableLine> lines) {
  final deposit = line.line.deposit?.invoiceId ?? '';
  final group = [
    for (final l in lines)
      if (deposit.isNotEmpty && l.line.deposit?.invoiceId == deposit) l,
  ];
  return group.any((l) => l.line.restatesPaidPart)
      ? {for (final l in group) l.lineId}
      : {line.lineId};
}

/// Why a quantity entered for one line cannot be sent.
enum CreditQuantityProblem { malformed, notPositive, overLeft }

/// The quantity [text] entered for [line]: null when it can be sent (or is
/// empty: that line is not credited), else its problem.
CreditQuantityProblem? creditQuantityProblem(CreditableLine line, String text) {
  final t = text.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  final read = ExactQuantity.tryParse(t);
  final q = read.value;
  if (q == null) return CreditQuantityProblem.malformed;
  if (q <= ExactQuantity.zero) return CreditQuantityProblem.notPositive;
  if (q > line.left) return CreditQuantityProblem.overLeft;
  return null;
}

/// The request's lines: every line with a quantity, in the invoice's order;
/// null while one of them has a problem or none has a quantity.
List<({String lineId, String quantity})>? creditNoteRequest(
  List<CreditableLine> lines,
  Map<String, String> entered,
) {
  final out = <({String lineId, String quantity})>[];
  for (final line in lines) {
    final text = (entered[line.lineId] ?? '').trim();
    if (text.isEmpty) continue;
    if (creditQuantityProblem(line, text) != null) return null;
    final q = ExactQuantity.parse(text.replaceAll(',', '.'));
    out.add((lineId: line.lineId, quantity: q.text));
  }
  return out.isEmpty ? null : out;
}
