// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2355 — the VAT TAX POINT: on which day the tax on a supply falls due,
// per country, and for how much. One engine, read by the declaration,
// the VAT report and the FEC/DATEV exports, so the three cannot
// disagree about the same invoice.
//
// A coworking sells services. The law dates the tax on them differently
// in every country the app serves:
//
// | country | the rule by default                                   | option        |
// |---------|-------------------------------------------------------|---------------|
// | FR      | each payment, when received (CGI art. 269-2-c); goods | débits        |
// |         | at their delivery (269-2-a, vat_goods_tax_point.dart) |               |
// | DE      | end of the month the service is performed (§ 13 UStG), | Ist (§ 20)   |
// |         | an earlier payment when received (Mindest-Ist)        |               |
// | ES      | the service period, prepayments when received (75 LIVA) | criterio de caja |
// | IT      | invoice or payment, whichever comes first (art. 6)    | IVA per cassa |
// | UK      | invoice or payment, whichever comes first (reg. 90)   | cash accounting |
// | CH      | the invoice (vereinbarte Entgelte, art. 39 MWSTG)      | vereinnahmte  |
// | CA      | invoice or payment, whichever comes first (ETA s. 168) | none         |
//
// Everywhere else the invoice date is the rule, with a cash option, which
// is what the app did before.
//
// The result is a list of DATED AMOUNTS per rate: an invoice paid in two
// instalments under a receipts rule falls into two periods, and the two
// parts add up to the invoice to the cent. A credit note follows its OWN
// tax point (its issue, or its refund under a receipts rule) and never
// re-opens the period of the invoice it corrects.
//
// Pure Dart: the CLI and the tests read it. #2357's SQL
// `compute_vat_return` (0402) is its twin on the server — the same rules,
// apportionment and rounding — and the declaration stores the server's
// figures; `vat_return_parity_test.dart` pins both to one fixture.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:meta/meta.dart';

import 'invoice.dart';
import 'invoice_kind.dart';
import 'invoice_line_commercial.dart';
import 'vat_goods_tax_point.dart';
import 'vat_rate.dart';
import 'vat_tax_point_policy.dart';

export 'vat_tax_point_policy.dart';

/// Money that settled part of a document — or, on a credit note, the
/// refund paid out. [cents] is positive either way.
class TaxPointPayment {
  const TaxPointPayment(this.on, this.cents);
  final DateTime on;
  final int cents;
}

/// What an invoice's amounts are added up by: the rate, and whether it is work on buildings abroad, which stands apart in a return.
typedef _Group = ({double percent, bool abroad});

/// One dated amount of one invoice at one rate.
class VatTaxPointAmount {
  const VatTaxPointAmount({
    required this.invoiceId,
    required this.on,
    required this.percent,
    required this.grossCents,
    required this.netCents,
    required this.vatCents,
    this.atDelivery = false,
    this.abroad = false,
  });

  final String invoiceId;

  /// The tax point, a date on the workspace's calendar.
  final DateTime on;
  final double percent;
  final int grossCents;
  final int netCents;
  final int vatCents;

  /// Whether the amount is of goods that fell due with their delivery. Only the parts ([vatTaxPointParts]) say so; in a
  /// sum per day and rate goods and services are one amount.
  final bool atDelivery;

  /// Whether the amount is of work on buildings abroad, which no box of a return reads.
  final bool abroad;

  /// Whether [on] lies in [start]..[end], both inclusive days.
  bool within(DateTime start, DateTime end) =>
      !on.isBefore(DateTime(start.year, start.month, start.day)) &&
      !on.isAfter(DateTime(end.year, end.month, end.day));
}

/// The dated amounts [invoice] declares under [basis], given the
/// [payments] it received (or, for a credit note, the refunds paid): one per
/// day and rate, the goods and the rest of [_taxPointPartsOf] added up. The
/// twin of `vat_return_amounts`.
@visibleForTesting
List<VatTaxPointAmount> taxPointsOf(
  Invoice invoice,
  List<TaxPointPayment> payments, {
  required VatTaxPointBasis basis,
  required TaxReferenceSet reference,
  required DateTime Function(DateTime instant) dayOf,
}) => _summed(_taxPointPartsOf(invoice, payments, basis: basis, reference: reference, dayOf: dayOf));

/// [parts] of one invoice added up per day and rate, in the order in which
/// each first appears; what comes to nothing is left out.
List<VatTaxPointAmount> _summed(List<VatTaxPointAmount> parts) {
  // only goods can meet another part on one day and at one rate
  if (!parts.any((p) => p.atDelivery)) return parts;
  final sums = <(DateTime, double, bool), VatTaxPointAmount>{};
  for (final p in parts) {
    final before = sums[(p.on, p.percent, p.abroad)];
    sums[(p.on, p.percent, p.abroad)] = VatTaxPointAmount(
      invoiceId: p.invoiceId,
      on: p.on,
      percent: p.percent,
      grossCents: (before?.grossCents ?? 0) + p.grossCents,
      netCents: (before?.netCents ?? 0) + p.netCents,
      vatCents: (before?.vatCents ?? 0) + p.vatCents,
      abroad: p.abroad,
    );
  }
  return [
    for (final sum in sums.values)
      if (sum.grossCents != 0 || sum.netCents != 0) sum,
  ];
}

/// The amounts of [taxPointsOf] before they are added up, each saying whether
/// it is of goods that fell due with their delivery. The books ask for them,
/// because the tax of goods and that of services wait on their own. The twin
/// of `vat_return_parts`.
///
/// A voided document and a settlement declare nothing: the settlement's
/// sources carry the VAT, and their payments arrive through
/// `accountingView`'s allocation.
List<VatTaxPointAmount> _taxPointPartsOf(
  Invoice invoice,
  List<TaxPointPayment> payments, {
  required VatTaxPointBasis basis,
  required TaxReferenceSet reference,
  required DateTime Function(DateTime instant) dayOf,
}) {
  if (invoice.isVoided || invoice.kind == InvoiceKind.settlement) {
    return const [];
  }
  final declared = frozenTaxPointBasis(invoice, basis, reference: reference);
  final gross = <_Group, int>{};
  final net = <_Group, int>{};
  for (final line in invoice.lines) {
    final group = (percent: line.vatPercent, abroad: line.isWorkAbroad);
    gross[group] = (gross[group] ?? 0) + line.amountCents;
    // #4162 -- a commercial line contributes the net the server froze on
    // it, never a split recomputed from its gross; a legacy line splits.
    net[group] = (net[group] ?? 0) + line.authoritativeNetCents;
  }
  if (gross.isEmpty) return const [];
  final total = gross.values.fold(0, (s, c) => s + c);
  final issued = dayOf(invoice.issuedAt);
  // Goods fall due whole on their day. What is left of each rate is dated by
  // the money below, measured on the whole document: 600 of 1,200 paid are
  // half of the services, whatever else the invoice holds.
  final delivered = <VatTaxPointAmount>[];
  var rest = total;
  for (final due in invoice.goodsDue(issued)) {
    final group = (percent: due.percent, abroad: false);
    gross[group] = gross[group]! - due.grossCents;
    net[group] = net[group]! - due.netCents;
    rest -= due.grossCents;
    if (due.grossCents == 0 && due.netCents == 0) continue;
    delivered.add(
      VatTaxPointAmount(
        invoiceId: invoice.id,
        on: due.on,
        percent: due.percent,
        grossCents: due.grossCents,
        netCents: due.netCents,
        vatCents: due.grossCents - due.netCents,
        atDelivery: true,
      ),
    );
  }
  final portions = total == 0
      // Settled by itself — its credits paid it before it was issued.
      ? [(on: issued, cents: 0)]
      : _portions(invoice, payments, declared, issued, total.abs(), dayOf);
  return [
    ...delivered,
    ..._slices(invoice.id, portions, gross, net, rest: rest, magnitude: total.abs()),
  ];
}

/// #2357 — the basis [invoice] declares on: [basis], unless the invoice
/// froze the other side of it when it was issued (`vat_exigibility` in
/// its legal snapshot, 0349/0401). The printed mention is what the
/// customer was told, so an invoice that said « on receipts » waits for
/// the money although the workspace has since opted for the invoice
/// date, and one that said « on the debits » is due when issued. The
/// SQL twin (`vat_return_amounts`, 0402) applies the same rule.
@visibleForTesting
VatTaxPointBasis frozenTaxPointBasis(
  Invoice invoice,
  VatTaxPointBasis basis, {
  required TaxReferenceSet reference,
}) {
  final snapshot = invoice.legalSnapshot;
  final frozen = snapshot?['vat_exigibility'];
  final seller = snapshot?['seller_country'];
  final policy = vatTaxPointPolicy(seller is String ? seller : '', reference: reference);
  if (frozen == 'payment' && basis.rule != VatTaxPointRule.receipt) {
    return VatTaxPointBasis(VatTaxPointRule.receipt, policy.cashBackstop);
  }
  if (frozen == 'invoice' && basis.rule == VatTaxPointRule.receipt) {
    return VatTaxPointBasis(
      policy.standard == VatTaxPointRule.receipt
          ? VatTaxPointRule.invoiceDate
          : policy.standard,
    );
  }
  return basis;
}

/// The document's magnitude, cut into dated portions under [basis].
List<({DateTime on, int cents})> _portions(
  Invoice invoice,
  List<TaxPointPayment> payments,
  VatTaxPointBasis basis,
  DateTime issued,
  int magnitude,
  DateTime Function(DateTime) dayOf,
) {
  final paid = [
    for (final p in payments)
      if (p.cents > 0) (on: dayOf(p.on), cents: p.cents),
  ]..sort((a, b) => a.on.compareTo(b.on));
  final out = <({DateTime on, int cents})>[];
  var left = magnitude;
  void put(DateTime on, int cents) {
    if (cents <= 0) return;
    if (out.isNotEmpty && out.last.on == on) {
      out[out.length - 1] = (on: on, cents: out.last.cents + cents);
    } else {
      out.add((on: on, cents: cents));
    }
    left -= cents;
  }

  // A credit note has no service of its own: it is due when issued, or
  // when refunded under a receipts rule — never in the original's period.
  final rule = invoice.isCreditNote && basis.rule != VatTaxPointRule.receipt
      ? VatTaxPointRule.invoiceDate
      : basis.rule;
  switch (rule) {
    case VatTaxPointRule.invoiceDate:
      put(issued, left);
    case VatTaxPointRule.receipt:
      final backstop = invoice.isCreditNote
          ? null
          : _backstop(basis.backstop, invoice, issued);
      for (final p in paid) {
        final on = backstop != null && p.on.isAfter(backstop) ? backstop : p.on;
        put(on, p.cents < left ? p.cents : left);
      }
      if (backstop != null) put(backstop, left);
    case VatTaxPointRule.servicePeriod:
      final end = _serviceEnd(invoice.period) ?? issued;
      for (final p in paid) {
        if (!p.on.isBefore(end)) break;
        put(p.on, p.cents < left ? p.cents : left);
      }
      put(end, left);
    case VatTaxPointRule.earlierOf:
      for (final p in paid) {
        if (!p.on.isBefore(issued)) break;
        put(p.on, p.cents < left ? p.cents : left);
      }
      put(issued, left);
  }
  return out;
}

/// The last day of a `YYYY-MM` service period; null when there is none.
DateTime? _serviceEnd(String? period) {
  final match = RegExp(r'^(\d{4})-(\d{2})').firstMatch(period ?? '');
  if (match == null) return null;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  if (month < 1 || month > 12) return null;
  return DateTime(year, month + 1, 0);
}

DateTime? _backstop(
  VatCashBackstop backstop,
  Invoice invoice,
  DateTime issued,
) => switch (backstop) {
  VatCashBackstop.none => null,
  VatCashBackstop.endOfFollowingYear => DateTime(
    (_serviceEnd(invoice.period) ?? issued).year + 1,
    12,
    31,
  ),
  VatCashBackstop.oneYearAfterIssue => DateTime(
    issued.year + 1,
    issued.month,
    issued.day,
  ),
};

/// Spreads each portion over the rates in proportion to their weight in
/// the document, CUMULATIVELY: the share of a rate after k portions is
/// computed from everything received so far, so the parts of a fully
/// settled document add up to its per-line arithmetic exactly — the
/// declaration matches the issued document to the cent, however many
/// instalments paid it. The rounding remainder of each step goes to the
/// widest rate. [rest] is what [gross] adds up to, [magnitude] the whole
/// document the portions are parts of; they differ by its goods.
List<VatTaxPointAmount> _slices(
  String invoiceId,
  List<({DateTime on, int cents})> portions,
  Map<_Group, int> gross,
  Map<_Group, int> net, {
  required int rest,
  required int magnitude,
}) {
  // the higher rate first, and at one rate the work abroad last, as the server orders them
  final rates = gross.keys.toList()
    ..sort((a, b) => a.percent == b.percent ? (a.abroad ? 1 : -1) : b.percent.compareTo(a.percent));
  final widest = rates.reduce(
    (a, b) => gross[a]!.abs() >= gross[b]!.abs() ? a : b,
  );
  final prevGross = {for (final r in rates) r: 0};
  final prevNet = {for (final r in rates) r: 0};
  final out = <VatTaxPointAmount>[];
  var received = 0;
  for (final portion in portions) {
    received += portion.cents;
    final complete = magnitude == 0 || received >= magnitude;
    final cumGross = <_Group, int>{};
    if (complete) {
      cumGross.addAll(gross);
    } else {
      var placed = 0;
      for (final r in rates) {
        cumGross[r] = (gross[r]! * received / magnitude).round();
        placed += cumGross[r]!;
      }
      final target = (rest * received / magnitude).round();
      cumGross[widest] = cumGross[widest]! + (target - placed);
    }
    for (final r in rates) {
      final cumNet = complete ? net[r]! : vatSplit(cumGross[r]!, r.percent).netCents;
      final g = cumGross[r]! - prevGross[r]!;
      final n = cumNet - prevNet[r]!;
      prevGross[r] = cumGross[r]!;
      prevNet[r] = cumNet;
      if (g == 0 && n == 0) continue;
      out.add(
        VatTaxPointAmount(
          invoiceId: invoiceId,
          on: portion.on,
          percent: r.percent,
          abroad: r.abroad,
          grossCents: g,
          netCents: n,
          vatCents: g - n,
        ),
      );
    }
  }
  return out;
}

/// The payments behind each invoice: the instalments recorded one by one
/// (`invoice_match_payments`, 0101) and the parts in which a credit note was
/// paid back, each on its day, when there are any, the aggregate
/// match otherwise (a settlement's allocation, a refund, an older row).
/// A match still awaiting validation pays nothing yet — the exports make
/// the same exclusion — and the instalments never count for more than
/// the confirmed aggregate.
@visibleForTesting
List<TaxPointPayment> paymentsOf(
  InvoiceMatch? match,
  List<TaxPointPayment> recorded,
) {
  if (match == null || match.pending) return const [];
  final instalments = [...recorded, for (final r in match.refunds) TaxPointPayment(r.paidAt, r.amountCents)];
  if (instalments.isEmpty) {
    return [TaxPointPayment(match.matchedAt, match.paidCents)];
  }
  final sorted = [...instalments]..sort((a, b) => a.on.compareTo(b.on));
  final out = <TaxPointPayment>[];
  var left = match.paidCents;
  for (final p in sorted) {
    if (left <= 0) break;
    final take = p.cents < left ? p.cents : left;
    out.add(TaxPointPayment(p.on, take));
    left -= take;
  }
  return out;
}

/// Every invoice's tax points — what the declaration, the VAT report and
/// the exports all read. [invoices] and [matches] are the accounting
/// view's (`accountingView`).
List<VatTaxPointAmount> vatTaxPointLedger(
  Iterable<Invoice> invoices, {
  Map<String, InvoiceMatch> matches = const {},
  Map<String, List<TaxPointPayment>> instalments = const {},
  VatTaxPointBasis basis = VatTaxPointBasis.invoiceDate,
  required TaxReferenceSet reference,
  required DateTime Function(DateTime instant) dayOf,
}) => [
  for (final invoice in invoices)
    ...taxPointsOf(
      invoice,
      paymentsOf(matches[invoice.id], instalments[invoice.id] ?? const []),
      basis: basis,
      reference: reference,
      dayOf: dayOf,
    ),
];

/// [vatTaxPointLedger] with the goods of an invoice apart from the rest: what
/// the books and the exports of the books read ([VatTaxPointIndex.waitingOf]).
List<VatTaxPointAmount> vatTaxPointParts(
  Iterable<Invoice> invoices, {
  Map<String, InvoiceMatch> matches = const {},
  Map<String, List<TaxPointPayment>> instalments = const {},
  VatTaxPointBasis basis = VatTaxPointBasis.invoiceDate,
  required TaxReferenceSet reference,
  required DateTime Function(DateTime instant) dayOf,
}) => [
  for (final invoice in invoices)
    ..._taxPointPartsOf(
      invoice,
      paymentsOf(matches[invoice.id], instalments[invoice.id] ?? const []),
      basis: basis,
      reference: reference,
      dayOf: dayOf,
    ),
];

/// The declaration lines of [start]..[end]: the tax points inside the
/// period, summed per rate, with the documents behind each rate.
List<VatDeclarationLine> vatDeclarationLinesOf(
  Iterable<VatTaxPointAmount> amounts,
  DateTime start,
  DateTime end,
) {
  final gross = <_Group, int>{};
  final net = <_Group, int>{};
  final count = <_Group, Set<String>>{};
  for (final a in amounts) {
    if (!a.within(start, end)) continue;
    final group = (percent: a.percent, abroad: a.abroad);
    gross[group] = (gross[group] ?? 0) + a.grossCents;
    net[group] = (net[group] ?? 0) + a.netCents;
    count.putIfAbsent(group, () => <String>{}).add(a.invoiceId);
  }
  final groups = gross.keys.toList()
    ..sort((a, b) => a.percent == b.percent ? (a.abroad ? 1 : -1) : b.percent.compareTo(a.percent));
  return [
    for (final g in groups)
      VatDeclarationLine(
        percent: g.percent,
        category: g.abroad ? vatAbroadCategory : '',
        grossCents: gross[g]!,
        netCents: net[g]!,
        vatCents: gross[g]! - net[g]!,
        invoiceCount: count[g]!.length,
      ),
  ];
}
