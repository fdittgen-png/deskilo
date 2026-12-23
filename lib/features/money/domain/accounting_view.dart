// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'billing_rules.dart';

/// #831 — the ACCOUNTING view of the invoices: what the accountant's
/// software must receive, as opposed to what the app shows.
///
/// A settlement (regrouping) is a management document — the one the
/// member pays, chases and reads — but it is NOT a sale: the revenue,
/// the VAT and the receivables live on the invoices it regroups, which
/// were issued, numbered and declared. So for every export and every
/// declaration the settlement is transparent: it leaves the list, and
/// the payment matched to it is ALLOCATED to its sources, oldest first
/// and to the cent, so each source's receivable is lettered exactly as
/// if it had been paid on its own. A partial payment of the settlement
/// pays the oldest sources first and leaves the youngest open; a
/// pending match (awaiting validation) allocates nothing yet.
///
/// The app shows the same truth from the member's side: a regrouped
/// invoice reads as "paid through INV-…" once its settlement is paid.
({List<Invoice> invoices, Map<String, InvoiceMatch> matches}) accountingView(
  List<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
) {
  final effective = Map<String, InvoiceMatch>.of(matches);
  final kept = <Invoice>[];
  for (final invoice in invoices) {
    if (invoice.kind == InvoiceKind.settlement) {
      // Its allocation, never the document itself.
      effective.remove(invoice.id);
      if (invoice.isVoided) continue;
      final match = matches[invoice.id];
      if (match == null || match.pending) continue;
      effective.addAll(_allocateSettlementPayment(invoice, match));
      continue;
    }
    kept.add(invoice);
  }
  return (invoices: kept, matches: effective);
}

/// The settlement's [match] spread over its sources in the snapshot's
/// order (issue order): every source takes what it is owed until the
/// paid amount runs out. A fully covered source gets the settlement's
/// own resolution; a partly covered one reads as a partial payment; an
/// uncovered one gets nothing and stays open.
Map<String, InvoiceMatch> _allocateSettlementPayment(
  Invoice settlement,
  InvoiceMatch match,
) {
  final out = <String, InvoiceMatch>{};
  var left = match.paidCents;
  // the money goes to the oldest sources first, a kept credit to what it leaves
  var money = left - match.keptCreditCents;
  for (final source in settlement.settles) {
    if (left <= 0) break;
    final take = left < source.totalCents ? left : source.totalCents;
    if (take <= 0) continue;
    final covered = take >= source.totalCents;
    out[source.invoiceId] = match.copyWith(
      invoiceId: source.invoiceId,
      // told one by one, the receipts name the invoice each of them pays
      receipts: _receiptsOf(source.invoiceId, match),
      paidCents: take,
      keptCreditCents: take - money.clamp(0, take),
      // the amount given up is the settlement's, never one source's
      writeoffCents: null,
      resolution: covered
          ? (match.settles == MatchResolution.underAccepted
                ? MatchResolution.exact.wire
                : match.resolution)
          : MatchResolution.underAccepted.wire,
      note: [
        if (match.note.isNotEmpty) match.note,
        'via ${settlement.number}',
      ].join(' — '),
    );
    left -= take;
    money -= take;
  }
  // A closed month can hold a receipt of an invoice that the money of today does not reach: its books keep it.
  for (final source in settlement.settles) {
    final receipts = _receiptsOf(source.invoiceId, match) ?? const [];
    if (receipts.isEmpty || out.containsKey(source.invoiceId)) continue;
    out[source.invoiceId] = match.copyWith(
      invoiceId: source.invoiceId,
      paidCents: 0,
      keptCreditCents: 0,
      writeoffAt: null,
      writeoffCents: null,
      resolution: MatchResolution.underAccepted.wire,
      receipts: receipts,
    );
  }
  return out;
}

/// The receipts of a grouping's [match] that pay the invoice [invoiceId]; null where the match tells none.
List<InvoiceReceipt>? _receiptsOf(String invoiceId, InvoiceMatch match) => switch (match.receipts) {
  null => null,
  final all => [
    for (final r in all)
      if (r.invoiceId == invoiceId) r,
  ],
};

/// The part of each payment of [settlement] that each of its invoices gets: the oldest invoice first takes what it is
/// owed, one payment after the other. [payment] is the place in [payments]. [over] is what was paid above the total: it
/// stands with the last invoice in the books, and the tax never counts it.
List<({String invoiceId, int payment, int cents, int over})> groupingShares(Invoice settlement, List<int> payments) {
  final sources = [
    for (final s in settlement.settles)
      if (s.totalCents > 0) s,
  ];
  final shares = <({String invoiceId, int payment, int cents, int over})>[];
  var at = 0;
  var filled = 0;
  for (final (n, payment) in payments.indexed) {
    var left = payment;
    while (left > 0 && at < sources.length) {
      final open = sources[at].totalCents - filled;
      final take = left < open ? left : open;
      left -= take;
      filled += take;
      final full = take == open;
      // Above the total there is no further invoice: the last one carries the rest.
      final over = full && at == sources.length - 1 ? left : 0;
      shares.add((invoiceId: sources[at].invoiceId, payment: n, cents: take, over: over));
      if (full) {
        at++;
        filled = 0;
      }
      if (over > 0) left = 0;
    }
    if (left > 0 && sources.isNotEmpty) {
      shares.add((invoiceId: sources.last.invoiceId, payment: n, cents: 0, over: left));
    }
  }
  return shares;
}

/// [instalments] as the tax due on payment reads them: the payments of a grouping, credits included, stand with the
/// invoices they pay, each on its day, up to what is confirmed as paid. [invoices] and [matches] are those [accountingView] is given. Every other
/// invoice keeps its own instalments.
Map<String, List<TaxPointPayment>> accountingInstalments(
  Iterable<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
  Map<String, List<TaxPointPayment>> instalments,
) {
  final out = Map.of(instalments);
  for (final invoice in invoices) {
    if (invoice.kind != InvoiceKind.settlement) continue;
    final told = out.remove(invoice.id) ?? const <TaxPointPayment>[];
    final match = matches[invoice.id];
    if (told.isEmpty || invoice.isVoided || match == null || match.pending) continue;
    final rest = match.paidCents - told.fold<int>(0, (sum, p) => sum + p.cents);
    // The list also holds a payment that still waits for its approval, so together they count for no more than what
    // is paid. It carries only day and amount: a waiting payment older than a confirmed one takes its place.
    final payments = <TaxPointPayment>[];
    var left = match.paidCents;
    for (final p in [
      // What no payment explains, as on old records, comes first, on the day of the match.
      if (rest > 0) TaxPointPayment(match.matchedAt, rest),
      ...[...told]..sort((a, b) => a.on.compareTo(b.on)),
    ]) {
      if (left <= 0) break;
      final take = p.cents < left ? p.cents : left;
      payments.add(TaxPointPayment(p.on, take));
      left -= take;
    }
    for (final s in groupingShares(invoice, [for (final p in payments) p.cents])) {
      if (s.cents > 0) out.putIfAbsent(s.invoiceId, () => []).add(TaxPointPayment(payments[s.payment].on, s.cents));
    }
  }
  return out;
}

/// #831 — how a regrouped source stands, seen through its settlement:
/// the settlement's confirmed match, allocated, or null while the
/// settlement is unpaid or its match awaits validation.
InvoiceMatch? effectiveMatchOf(
  Invoice source,
  Invoice settlement,
  InvoiceMatch? settlementMatch,
) {
  if (settlementMatch == null || settlementMatch.pending) {
    return null;
  }
  return _allocateSettlementPayment(settlement, settlementMatch)[source.id];
}
