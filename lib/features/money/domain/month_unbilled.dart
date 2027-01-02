// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What of a month no document holds, told from the lines its next bill is made of.
import 'dart:math' as math;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

/// Whether [line] belongs to [kind]'s document — the server's own split
/// (`invoice_lines_for`, 0142): subscription lines alone, or everything
/// else.
bool lineBelongsTo(InvoiceLine line, InvoiceKind kind) => switch (kind) {
      InvoiceKind.subscription => line.kind == 'subscription',
      InvoiceKind.usage => line.kind != 'subscription',
      InvoiceKind.full || InvoiceKind.settlement => true,
      // #3730 — a kind this app does not know claims no line.
      InvoiceKind.unknown => false,
    };

/// The lines and the total of [bill], a whole month, that an invoice of [kind] states: what a page shows before it is
/// issued is what is issued. Empty when [kind] is null, as invoices hold the whole month already, and when it holds
/// credits and no charge: a month with credits alone makes no document (the server's own rule, `invoice_lines_for`).
({List<InvoiceLine> lines, int totalCents}) billPartOf(
  ({List<InvoiceLine> lines, int totalCents}) bill,
  InvoiceKind? kind,
) {
  final lines = [if (kind != null) ...bill.lines.where((l) => lineBelongsTo(l, kind))];
  // A month of 0.00 holds no credit and is stated as it is.
  if (lines.any((l) => l.amountCents < 0) && !lines.any((l) => l.amountCents > 0)) return (lines: const [], totalCents: 0);
  return (
    lines: lines,
    totalCents: kind == InvoiceKind.full ? bill.totalCents : lines.fold(0, (sum, l) => sum + l.amountCents + l.taxCents),
  );
}

/// What of a month no document holds: [chargesCents] is what was used, [paymentsCents] what was received and
/// [creditsCents] what else counts for the person (an approved expense, a correction). None is below zero.
typedef MonthUnbilled = ({int chargesCents, int paymentsCents, int creditsCents});

/// The kinds of line that state a whole month's use in one amount: such a line grows, it is never added a second time.
const _growing = {'overage', 'accessories', 'level', 'office', 'desk'};

/// The amount of [line] before the sales tax an invoice adds to it, which a line not invoiced yet does not carry.
int _netOf(InvoiceLine line) => line.amountCents - line.taxCents;

/// What of [monthLines], the lines a bill of the whole month is made of today, none of [documents] holds.
///
/// [documents] are the standing invoices of that month. One of them holds the lines of its kind, as the server splits
/// a month; what came after an invoice of the use is what its own lines do not state. The lines are compared one by
/// one and never the totals, because a total also carries taxes, payments and credits.
///
/// Null when it is not known: the lines could not be read, or a document is of a kind this app does not know.
MonthUnbilled? unbilledOf(Iterable<InvoiceLine>? monthLines, Iterable<Invoice> documents) {
  if (monthLines == null || documents.any((d) => d.kind == InvoiceKind.unknown)) return null;
  final holders = documents.where((d) => d.kind != InvoiceKind.settlement);
  final held = holders.expand((d) => d.lines).where((l) => l.kind != 'subscription').toList();
  // The fee is one line a month, and an invoice freezes its terms: whoever holds it holds all of it.
  final open = monthLines.where((l) => l.kind != 'subscription' || !holders.any((d) => lineBelongsTo(l, d.kind)));
  final entries = _entriesLeft(open, held);
  int sum(Iterable<InvoiceLine> lines) => lines.fold(0, (cents, l) => cents + _netOf(l));
  return (
    chargesCents:
        _growing.fold(0, (cents, kind) => cents + _grownCents(_ofKind(open, kind), _ofKind(held, kind))) +
        sum(entries.where((l) => l.amountCents > 0)),
    paymentsCents: -sum(entries.where((l) => l.amountCents < 0 && l.kind == 'payment')),
    creditsCents: -sum(entries.where((l) => l.amountCents < 0 && l.kind != 'payment')),
  );
}

/// The lines of [kind] among [lines].
List<InvoiceLine> _ofKind(Iterable<InvoiceLine> lines, String kind) => [...lines.where((l) => l.kind == kind)];

/// The entries of the account among [open], a line each, that none of [held] states.
List<InvoiceLine> _entriesLeft(Iterable<InvoiceLine> open, List<InvoiceLine> held) {
  return [...open.where((l) => !_growing.contains(l.kind))]
    // By kind and amount, not by the label: an invoice may write the same entry in the words of its own language.
    ..removeWhere((l) => _take(held, (h) => h.kind == l.kind && _netOf(h) == _netOf(l)))
    // A credit an invoice took off its total may have been used up in part since: what is left of it is still that one.
    ..removeWhere((l) => l.amountCents < 0 && _take(held, (h) => h.kind == l.kind && _netOf(h) < _netOf(l)));
}

/// Takes the first of [held] that fits out of the list, so that no line stands for two; false when none does.
bool _take(List<InvoiceLine> held, bool Function(InvoiceLine line) fits) {
  final at = held.indexWhere(fits);
  if (at < 0) return false;
  held.removeAt(at);
  return true;
}

/// What [now] states beyond [held], lines of one growing kind. Half-days are counted and cost their rate of today;
/// the other kinds carry an amount alone. Less than what is held is nothing: an invoice does not shrink.
int _grownCents(List<InvoiceLine> now, List<InvoiceLine> held) {
  int cents(List<InvoiceLine> lines) => lines.fold(0, (sum, l) => sum + _netOf(l));
  int count(List<InvoiceLine> lines) => lines.fold(0, (sum, l) => sum + l.quantity);
  if (now.isEmpty) return 0;
  if (held.isEmpty) return cents(now);
  if (now.first.kind != 'overage') return math.max(0, cents(now) - cents(held));
  final more = count(now) - count(held);
  return more <= 0 ? 0 : (cents(now) * more / count(now)).round();
}
