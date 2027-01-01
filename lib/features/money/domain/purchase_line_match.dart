// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4964 -- a supplier bill compared with its order, line by line: what each order line ordered, what was accepted
// of it (received, less what went back to the supplier), what the order's earlier approved bills already charged
// (less their credits), and what this bill proposes, in quantity and in price. The quantity the bill charges beyond
// what is left to charge is unmatched, and what it charges beyond the accepted goods at the ordered prices is its
// exposure. One calculation, exported by purchase_match.dart: the bill entry, the approval and the Demo call it.
// The variance, its tolerance and the hold stay #4968's (varianceHeld, purchase_variance_hold): this is the
// drill-down beneath them, never a second rule.
//
// A credit note for the price of goods that stay changes what its bill charges and not how much: the billed quantity stands,
// and its amount comes off the price.
//
// A bill line is allocated to the order line of the same catalogue item, else to the free-text line of the same
// description; its unit is converted to the order line's exactly, by one defined step, or it is not compared. A
// line the order does not have (a service, freight, another charge), an advance, a bill to no order and a bill in
// another currency are not compared, each with its reason.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'purchase_draft.dart';
import 'purchase_line.dart';
import 'purchase_line_amounts.dart';
import 'purchase_match.dart';
import 'purchase_order.dart';
import 'purchase_order_receipt.dart';

/// One step from a unit to another (1 from = num / den to), or null when none is defined (unit_conversions.dart).
typedef UnitStep = ({int num, int den})? Function(String from, String to);

/// Why a bill, or one of its lines, is not compared with the order.
enum LineMatchSkip {
  /// The bill charges no order.
  noOrder,

  /// The bill is in another currency than the order.
  otherCurrency,

  /// An advance or a deposit: nothing was delivered for it yet.
  advance,

  /// The order has no such line: a service, freight or another charge.
  notOnOrder,

  /// Its unit has no defined conversion to the order line's, or none exact.
  unit,
}

/// One line of a supplier bill (or credit note) as the match reads it: what it charges, in what unit, before VAT.
class MatchBillLine {
  const MatchBillLine({
    required this.quantity,
    required this.netCents,
    this.serviceId,
    this.description = '',
    this.unit = '',
    this.advance = false,
    int? grossCents,
  }) : grossCents = grossCents ?? netCents;

  factory MatchBillLine.fromJson(JsonReader r) => MatchBillLine(
    serviceId: r.stringOrNull('service_id'),
    description: r.stringOr('description'),
    quantity: orderQuantityOf(r.raw('quantity') ?? 1),
    unit: r.stringOr('unit'),
    netCents: lineNetCents(
      netCents: r.intOrNull('net_cents'),
      grossCents: r.integer('gross_cents'),
      taxCents: r.intOrNull('tax_cents'),
    ),
    grossCents: r.integer('gross_cents'),
    advance: const {'prepayment', 'deposit'}.contains(r.stringOr('recognition_kind')),
  );

  /// The line [l] of a draft that is still being entered.
  factory MatchBillLine.ofDraft(PurchaseLineDraft l) => MatchBillLine(
    serviceId: l.item?.serviceId,
    description: l.description,
    quantity: orderQuantityOf(l.chargedQuantity),
    unit: l.chargedUnit,
    netCents: lineNetCents(grossCents: l.grossCents, taxCents: l.taxCents),
    grossCents: l.grossCents,
    advance: const {PurchasePurpose.prepayment, PurchasePurpose.deposit}.contains(PurchasePurpose.fromWire(l.recognitionKind)),
  );

  final String? serviceId;
  final String description;
  final ExactQuantity quantity;
  final String unit;
  final int netCents;

  /// The same with its VAT.
  final int grossCents;

  /// A prepayment or a deposit (its purpose).
  final bool advance;
}

/// A bill or credit note of the order, with its lines: what the comparison counts and links to.
class MatchBill {
  const MatchBill({
    required this.id,
    required this.lines,
    this.reference = '',
    this.approved = false,
    this.pending = false,
    this.credit = false,
    this.withdrawn = false,
    this.stateWire = '',
    this.grossCents = 0,
    this.currency = '',
    this.priceCredits = const [],
  });

  /// A `purchase_documents` row with its `purchase_lines`, and what the credit notes applied to it took off its prices.
  factory MatchBill.fromJson(Object? raw, {List<MatchBillLine> priceCredits = const []}) {
    final r = JsonReader.of(raw, context: 'order bill');
    final state = r.stringOr('state');
    return MatchBill(
      id: r.string('id'),
      reference: r.stringOr('original_reference'),
      approved: state == 'approved',
      pending: state == 'pending',
      credit: r.stringOr('kind') == 'credit_note',
      withdrawn: const {'cancelled', 'rejected'}.contains(state),
      stateWire: state,
      grossCents: r.objects('purchase_lines', (l) => l.integer('gross_cents')).fold(0, (sum, c) => sum + c),
      currency: r.stringOr('currency'),
      lines: r.objects('purchase_lines', MatchBillLine.fromJson),
      priceCredits: priceCredits,
    );
  }

  final String id;
  final String reference;
  final List<MatchBillLine> lines;

  /// Approved: it counts as billed before. Pending: it awaits another decision against the same goods.
  final bool approved;
  final bool pending;

  /// A supplier credit note: what it credits is taken off what was billed.
  final bool credit;

  /// Cancelled or refused: it charges the order nothing, so the supplier's bill is still to be recorded.
  final bool withdrawn;

  /// The document's state in the server's word, what it comes to with VAT and in which currency: how the page of the
  /// order names the bill.
  final String stateWire;
  final int grossCents;
  final String currency;

  /// What the credit notes applied to this bill took off its prices: amounts, without a quantity.
  final List<MatchBillLine> priceCredits;
}

/// An order, its deliveries and every bill charging it: what the comparison of one of them reads.
class OrderBills {
  const OrderBills({required this.order, required this.receipts, required this.bills});

  final PurchaseOrder order;
  final List<PurchaseOrderReceipt> receipts;
  final List<MatchBill> bills;

  /// Whether a bill of the supplier names the order; a credit note and a bill that was withdrawn are none.
  bool get billed => bills.any((b) => !b.credit && !b.withdrawn);
}

ExactQuantity _max0(ExactQuantity q) => q.isNegative ? ExactQuantity.zero : q;
ExactQuantity _min(ExactQuantity a, ExactQuantity b) => a <= b ? a : b;

/// One order line compared: everything in the order line's unit, at its ordered price.
class LineComparison {
  const LineComparison({
    required this.line,
    required this.returned,
    required this.billedBefore,
    required this.proposed,
    required this.proposedNetCents,
    this.proposedGrossCents,
    this.proposedParts = 1,
    this.pendingElsewhere,
  });

  final PurchaseOrderLine line;

  /// What went back to the supplier after it was accepted.
  final ExactQuantity returned;

  /// What the order's approved bills charged of the line, less their credits.
  final ExactQuantity billedBefore;

  /// What this bill charges of the line, and its net.
  final ExactQuantity proposed;
  final int proposedNetCents;

  /// The same with VAT, where the bill may agree with the order by that amount as well; null where it may not.
  final int? proposedGrossCents;

  /// How many lines of the bill charge it: each may round its tax by itself.
  final int proposedParts;

  /// What other bills awaiting approval charge of the line: the same goods may be claimed twice.
  final ExactQuantity? pendingElsewhere;

  ExactQuantity get ordered => line.ordered;

  /// What was accepted and kept: received, less returned.
  ExactQuantity get accepted => _max0(line.receivedQuantity - returned);

  /// What is left to charge: accepted, less what was billed before.
  ExactQuantity get available => _max0(accepted - billedBefore);

  /// What this bill charges beyond what is left to charge.
  ExactQuantity get unmatched => _max0(proposed - available);

  /// What the matched part comes to at the ordered price.
  int get expectedCents => _expected.netCents;

  LineAmounts get _expected => line.amountsOf(_min(proposed, available));

  /// Whether the bill charges [ordered] with VAT, where that amount counts: how the supplier rounded the tax makes no difference then.
  /// Before VAT it is apart by no more than such rounding, a cent for each line: beyond that the bill has another rate of VAT.
  bool _agreesWithVat(LineAmounts ordered) => switch (proposedGrossCents) {
    final gross? => gross == ordered.grossCents && (proposedNetCents - ordered.netCents).abs() <= proposedParts + 1,
    null => false,
  };

  /// What this bill charges beyond the accepted goods at the ordered prices; never below zero.
  int get exposureCents => proposedNetCents > expectedCents && !_agreesWithVat(_expected) ? proposedNetCents - expectedCents : 0;

  /// The bill's price against the ordered price for the quantity it charges: above zero it charges more.
  int get priceDifferenceCents {
    final ordered = line.amountsOf(proposed);
    return _agreesWithVat(ordered) ? 0 : proposedNetCents - ordered.netCents;
  }

  bool get matches => unmatched.isZero && exposureCents == 0;
}

/// A bill compared with its order: each order line it charges, what is not compared and why.
class BillComparison {
  const BillComparison({this.lines = const [], this.notCompared = const [], this.whole});

  final List<LineComparison> lines;
  final List<({MatchBillLine line, LineMatchSkip why})> notCompared;

  /// Set when the bill as a whole is not compared.
  final LineMatchSkip? whole;

  int get exposureCents => lines.fold(0, (s, l) => s + l.exposureCents);

  /// Compared, every line within what is left to charge at the ordered prices, nothing left uncompared.
  bool get matches => whole == null && notCompared.isEmpty && lines.every((l) => l.matches);
}

/// The order line [l] is allocated to, with its quantity in that line's unit; or why it is not compared.
({PurchaseOrderLine? line, ExactQuantity quantity, LineMatchSkip? why}) _allocate(
  MatchBillLine l,
  List<PurchaseOrderLine> lines, {
  UnitStep? unitStep,
}) {
  if (l.advance) return (line: null, quantity: l.quantity, why: LineMatchSkip.advance);
  final text = l.description.trim().toLowerCase();
  final ofItem = lines.where((o) => l.serviceId != null && o.serviceId == l.serviceId);
  // two variants of one item are two lines of an order: the words of the bill tell which one it charges
  final line =
      ofItem.where((o) => o.text.trim().toLowerCase() == text).firstOrNull ??
      ofItem.firstOrNull ??
      lines.where((o) => l.serviceId == null && o.serviceId == null && text.isNotEmpty && o.description.trim().toLowerCase() == text).firstOrNull;
  if (line == null) return (line: null, quantity: l.quantity, why: LineMatchSkip.notOnOrder);
  if (l.unit.isEmpty || line.unit.isEmpty || l.unit == line.unit) return (line: line, quantity: l.quantity, why: null);
  final step = unitStep?.call(l.unit, line.unit);
  final converted = step == null ? null : l.quantity.scaled(step.num, step.den).value;
  return converted == null
      ? (line: null, quantity: l.quantity, why: LineMatchSkip.unit)
      : (line: line, quantity: converted, why: null);
}

/// What the bills of [of], [billId] aside, charge of each order line (by its number): the approved ones, a credit note
/// taking its quantity off, and the ones awaiting approval.
({Map<int, ExactQuantity> before, Map<int, ExactQuantity> pending}) _billedByLine(
  OrderBills of, {
  String? billId,
  UnitStep? unitStep,
}) {
  final before = <int, ExactQuantity>{};
  final pending = <int, ExactQuantity>{};
  for (final b in of.bills) {
    if (b.id == billId || !(b.approved || b.pending)) continue;
    for (final l in b.lines) {
      final a = _allocate(l, of.order.lines, unitStep: unitStep);
      if (a.line == null) continue;
      final into = b.approved ? before : pending;
      into[a.line!.lineNo] = (into[a.line!.lineNo] ?? ExactQuantity.zero) + (b.credit ? -a.quantity : a.quantity);
    }
  }
  return (before: before, pending: pending);
}

/// What a bill comes to, tax included, and the tax in it, in minor units.
typedef BillAmounts = ({int grossCents, int taxCents});

/// What charging [quantity] of [line] comes to at the ordered price, with the line's VAT.
BillAmounts billAmountsOf(PurchaseOrderLine line, ExactQuantity quantity) {
  final amounts = line.amountsOf(quantity);
  return (grossCents: amounts.grossCents, taxCents: amounts.grossCents - amounts.netCents);
}

/// A part of an order line with what it comes to.
typedef _LinePart = ({PurchaseOrderLine line, ExactQuantity quantity, LineAmounts amounts});

/// What the accepted goods of the order of [of] leave to charge: each line with its quantity and its amounts.
/// Never more in all than the accepted goods less every approved bill, which is what the server holds a bill against: an
/// earlier bill that names no item lowers it too, taken off the lines in their order. Reckoned with VAT where every price of what
/// arrived has it, else before VAT. Null while nothing was accepted.
List<_LinePart>? _leftToCharge(OrderBills of, {UnitStep? unitStep}) {
  final lines = of.order.lines;
  if (lines.every((l) => l.receivedQuantity.isZero)) return null;
  final before = _billedByLine(of, unitStep: unitStep).before;
  final quantities = [for (final l in lines) _max0(l.receivedQuantity - (before[l.lineNo] ?? ExactQuantity.zero))];
  final acceptedGross = of.order.acceptedGrossCents;
  final withVat = acceptedGross != null;
  final whole = [for (final (i, l) in lines.indexed) l.amountsOf(quantities[i])];
  int chargedOf(LineAmounts a) => withVat ? a.grossCents : a.netCents;
  final amounts = whole.map(chargedOf).toList();
  final left = expectedPayableCents(
    acceptedCents: acceptedGross ?? of.order.acceptedCents,
    billedBeforeCents: of.bills
        .where((b) => b.approved && !b.credit)
        .fold(0, (s, b) {
          int charged(List<MatchBillLine> lines) => lines.fold(0, (t, l) => t + (withVat ? l.grossCents : l.netCents));
          return s + charged(b.lines) - charged(b.priceCredits);
        }),
  );
  var over = amounts.fold(0, (s, n) => s + n) - left;
  final out = <_LinePart>[];
  for (final (i, l) in lines.indexed) {
    final off = over <= 0 ? 0 : (over < amounts[i] ? over : amounts[i]);
    over -= off;
    // a line whose whole amount an earlier bill already took has nothing left of it
    final none = off > 0 && off == amounts[i];
    final charged = off == 0 ? whole[i] : lineAmountsFrom(amounts[i] - off, percent: l.vatRatePercent, gross: withVat);
    out.add((line: l, quantity: none ? ExactQuantity.zero : quantities[i], amounts: charged));
  }
  return out;
}

/// What the lines of a bill say beside what the order says of them: what each was bought for, whether it is a bought
/// service, and the percent of its VAT that may be deducted.
typedef BillLineUse = ({PurchasePurpose purpose, bool isService, double deductiblePct});

/// The lines a new bill against the order of [of] starts with: item, description, unit, price and VAT as ordered, each with
/// what its accepted goods leave to charge, or with all it ordered while nothing of the order was accepted. A line with
/// nothing left is left out. An order line without VAT is "No VAT" on the bill: the order's was decided when it was saved.
/// [useOf] says what each line is bought for; [only] keeps the order line of that number alone.
List<PurchaseLineDraft> billLinesOf(OrderBills of, {required BillLineUse Function(PurchaseOrderLine line) useOf, UnitStep? unitStep, int? only}) {
  final left =
      _leftToCharge(of, unitStep: unitStep) ??
      [for (final l in of.order.lines) (line: l, quantity: l.ordered, amounts: l.amounts)];
  return [
    for (final (:line, :quantity, :amounts) in left)
      if (!quantity.isZero && (only == null || line.lineNo == only)) _billLine(line, double.parse(quantity.text), amounts, useOf(line)),
  ];
}

/// [quantity] of the order line [l] as a line of a bill that comes to [amounts].
PurchaseLineDraft _billLine(PurchaseOrderLine l, double quantity, LineAmounts amounts, BillLineUse use) {
  final tax = amounts.grossCents - amounts.netCents;
  final item = l.serviceId;
  return PurchaseLineDraft.atRate(
    grossCents: amounts.grossCents,
    percent: l.vatRatePercent ?? 0,
    deductiblePct: use.deductiblePct,
    description: l.text,
    recognitionKind: use.purpose.wire,
  ).withPrintedTax(tax, deductiblePct: use.deductiblePct).charging(
    isService: use.isService,
    item: item == null ? null : PurchaseItem(serviceId: item, quantity: quantity, unit: l.unit),
    quantity: quantity,
    unit: l.unit,
  );
}

/// Compares the bill [billId] (its lines [proposed], in [billCurrency]) with its order of [bills]: the order's
/// other approved bills count as billed before (a credit note takes its quantity off), its other pending bills as
/// pending elsewhere, and what was credited of its prices comes off the lines it charges. [returned] is what went back to the supplier of each order line (by its number).
BillComparison compareBill({
  required OrderBills? of,
  required String billCurrency,
  required List<MatchBillLine> proposed,
  String? billId,
  Map<int, ExactQuantity> returned = const {},
  UnitStep? unitStep,
}) {
  if (of == null) return const BillComparison(whole: LineMatchSkip.noOrder);
  if (of.order.currency != billCurrency) return const BillComparison(whole: LineMatchSkip.otherCurrency);
  final lines = of.order.lines;
  final (:before, :pending) = _billedByLine(of, billId: billId, unitStep: unitStep);
  final withVat = of.order.acceptedGrossCents != null;
  final charged = <int, ({ExactQuantity q, int net, int gross, int parts})>{};
  final skipped = <({MatchBillLine line, LineMatchSkip why})>[];
  for (final l in proposed) {
    final a = _allocate(l, lines, unitStep: unitStep);
    if (a.line == null) {
      skipped.add((line: l, why: a.why!));
      continue;
    }
    final was = charged[a.line!.lineNo];
    charged[a.line!.lineNo] = (q: (was?.q ?? ExactQuantity.zero) + a.quantity, net: (was?.net ?? 0) + l.netCents, gross: (was?.gross ?? 0) + l.grossCents, parts: (was?.parts ?? 0) + 1);
  }
  for (final credited in of.bills.where((b) => b.id == billId).expand((b) => b.priceCredits)) {
    final no = _allocate(credited, lines, unitStep: unitStep).line?.lineNo;
    final was = charged[no];
    if (was == null) continue;
    charged[no!] = (q: was.q, net: was.net - credited.netCents, gross: was.gross - credited.grossCents, parts: was.parts + 1);
  }
  return BillComparison(
    lines: [
      for (final o in lines)
        if (charged[o.lineNo] case final c?)
          LineComparison(
            line: o,
            returned: returned[o.lineNo] ?? ExactQuantity.zero,
            billedBefore: before[o.lineNo] ?? ExactQuantity.zero,
            proposed: c.q,
            proposedNetCents: c.net,
            proposedGrossCents: withVat ? c.gross : null,
            proposedParts: c.parts,
            pendingElsewhere: pending[o.lineNo],
          ),
    ],
    notCompared: skipped,
  );
}
