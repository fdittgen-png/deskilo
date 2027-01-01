// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The credit note a supplier writes for a bill, as it is recorded: which bill it names, which quantity of each line it
// takes back, what that comes to and what the bill owes afterwards. The draft goes to `save_purchase_draft_v1`; the server
// decides by itself whether the note may be applied.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'purchase.dart';
import 'purchase_bill_amounts.dart';
import 'purchase_order_receipt.dart';

/// The bill a credit note names, as the page of the note shows it.
class CorrectedBill {
  const CorrectedBill({required this.id, required this.reference, this.date});

  /// Reads `original_document`.
  factory CorrectedBill.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'corrected bill');
    return CorrectedBill(id: r.string('id'), reference: r.stringOr('reference'), date: DateTime.tryParse(r.stringOr('date')));
  }

  final String id;
  final String reference;
  final DateTime? date;
}

/// What one line of an earlier credit note took off its bill.
typedef CreditedLine = ({String description, ExactQuantity quantity, String unit, int grossCents});

/// What one line of an earlier credit note took off the price of its goods, with its VAT and before it. A note whose VAT nobody
/// stated names no [netCents].
typedef CreditedPrice = ({String description, String unit, int? netCents, int grossCents});

/// What an applied note for the price did to the value of its goods, in the money of the business: how much less those on hand
/// are worth and those gone cost, and how much only took back what the bill charged above the order, whose price the goods have.
typedef CreditedGoods = ({int onHandMinor, int goneMinor, int aboveOrderCents});

/// Reads `credit_goods`; null for a note that corrects no price, and for a reader who does not see what goods cost.
CreditedGoods? creditedGoodsFromJson(JsonReader? r) => r == null
    ? null
    : (onHandMinor: r.integer('on_hand_minor'), goneMinor: r.integer('gone_minor'), aboveOrderCents: r.integer('above_order_cents'));

/// Sets the credit notes of suppliers against their bills, and takes one back.
abstract interface class SupplierCreditNoteWrites {
  /// Applies a drafted credit note to the bill it names (another person than the one who captured it), also when that bill is
  /// held or paid: what is above the rest of the bill is owed by the supplier. Returns the new state.
  Future<PurchaseState> applyCreditNote(String workspaceId, String purchaseId, int revision, String requestId);

  /// Takes the applied note [purchaseId] back for a [reason]: its bill owes the amount again, and goods, VAT and books stand as
  /// before it. Refused once a part of what the supplier owes from it was used. Returns the new state.
  Future<PurchaseState> takeBackCreditNote(String workspaceId, String purchaseId, int revision, {required String reason, required String requestId});
}

/// One credit note of a bill, as the page of the bill lists it.
class BillCreditNote {
  const BillCreditNote({
    required this.id,
    required this.reference,
    required this.grossCents,
    this.date,
    this.applied = false,
    this.withdrawn = false,
    this.lines = const [],
    this.prices = const [],
  });

  /// Reads one entry of `credit_notes`.
  factory BillCreditNote.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'credit note of a bill');
    final state = PurchaseState.of(r.stringOrNull('state'));
    final lines = [for (final l in r.list('lines')) JsonReader.of(l, context: 'credited line')];
    bool ofPrice(JsonReader l) => l.boolOr('price_only', fallback: false);
    return BillCreditNote(
      id: r.string('id'),
      reference: r.stringOr('reference'),
      grossCents: r.integer('gross_cents'),
      date: DateTime.tryParse(r.stringOr('date')),
      applied: state == PurchaseState.approved,
      withdrawn: state == PurchaseState.rejected || state == PurchaseState.cancelled,
      lines: [
        for (final l in lines)
          if (!ofPrice(l))
            (
              description: l.stringOr('description'),
              quantity: _exact(l.doubleOrNull('quantity') ?? 0),
              unit: l.stringOr('unit'),
              grossCents: l.integer('gross_cents'),
            ),
      ],
      prices: [
        for (final l in lines)
          if (ofPrice(l))
            (
              description: l.stringOr('description'),
              unit: l.stringOr('unit'),
              netCents: l.intOrNull('net_cents'),
              grossCents: l.integer('gross_cents'),
            ),
      ],
    );
  }

  final String id;
  final String reference;
  final int grossCents;
  final DateTime? date;

  /// Whether it was set against the bill; a draft was not yet.
  final bool applied;

  /// Whether it was given up and takes nothing off the bill.
  final bool withdrawn;

  /// The goods it takes back, and the prices it corrects.
  final List<CreditedLine> lines;
  final List<CreditedPrice> prices;
}

/// The server's answer, before a note is recorded, to who may apply it. Null in a bill read by somebody who may record none.
class CreditNoteRule {
  const CreditNoteRule({required this.decides, this.anyAmount = false, this.belowCents = 0, this.waits = noDecisionWaits});

  /// Reads `credit_note_rule`.
  factory CreditNoteRule.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'credit note rule');
    return CreditNoteRule(
      decides: r.isTrue('decides'),
      anyAmount: r.isTrue('any_amount'),
      belowCents: r.intOrNull('below_cents') ?? 0,
      waits: decisionWaitsOf(r),
    );
  }

  /// Whether the person decides purchases at all.
  final bool decides;

  /// Whether they may apply a note of their own at any amount.
  final bool anyAmount;

  /// Below this amount of the bill's currency they may apply one of their own; 0 for never.
  final int belowCents;

  /// Who else can apply it.
  final DecisionWaits waits;

  /// Whether the person may apply a note of [cents] they record themselves.
  bool mayApply(int cents) => decides && (anyAmount || cents < belowCents);
}

ExactQuantity _exact(double value) => ExactQuantity.tryParse(value.toString()).value ?? ExactQuantity.zero;
ExactQuantity _min(ExactQuantity a, ExactQuantity b) => a < b ? a : b;
ExactQuantity _max0(ExactQuantity q) => q.isNegative ? ExactQuantity.zero : q;

/// [cents] times [part] of [whole], half a cent rounded up.
int _share(int cents, BigInt part, BigInt whole) =>
    whole == BigInt.zero ? 0 : ((BigInt.from(cents) * part * BigInt.two + whole) ~/ (whole * BigInt.two)).toInt();

/// One line of the bill as a credit note can take it back.
class CreditableLine {
  const CreditableLine({
    required this.line,
    required this.left,
    required this.leftCents,
    required this.start,
    required this.leftNetCents,
    this.startNetCents = 0,
    this.repriced = false,
  });

  /// The line as the bill charges it.
  final PurchaseLine line;

  /// What the applied credit notes left of it: the most a further note takes back, and what that comes to.
  final ExactQuantity left;
  final int leftCents;

  /// The same before VAT: the most a further note takes off the price. With a VAT nobody stated it is the amount itself.
  final int leftNetCents;

  /// The quantity the form starts with.
  final ExactQuantity start;

  /// The amount before VAT the form starts with where the price is credited: what the bill charges above the order.
  final int startNetCents;

  /// Whether an applied note took something off the price, so that a piece has the price that is left.
  final bool repriced;

  /// Whether the line names no quantity, so that an amount is typed for it.
  bool get byAmount => line.serviceId == null && line.quantity == 1 && line.unit.isEmpty;

  /// What [quantity] of the line comes to at the price of the bill. All that is left of it gives exactly the cents left.
  int centsOf(ExactQuantity quantity) => quantity == left
      ? leftCents
      : repriced
      ? _share(leftCents, quantity.micro, left.micro)
      : _share(line.grossCents, quantity.micro, _exact(line.quantity).micro);

  /// [quantity] of the line as the note states it, with the rate, the deductible share and the purpose of the bill.
  PurchaseLineDraft draftOf(ExactQuantity quantity) => _draft(centsOf(quantity), double.parse(quantity.text));

  /// The amount [cents] of a line without a quantity.
  PurchaseLineDraft draftOfAmount(int cents) => _draft(cents, 1);

  /// [netCents] before VAT off the price of the line: its VAT is that of the bill, and no goods go with it. All that is left
  /// gives exactly the cents left.
  PurchaseLineDraft draftOfPrice(int netCents) {
    final l = PurchaseLineDraft.ofLine(line);
    final (rate, stated) = (l.taxRatePercent, l.taxCents);
    final added = stated == null
        ? 0
        : rate == null
        ? _share(stated, BigInt.from(netCents), BigInt.from(line.grossCents - stated))
        : (netCents * rate / 100).round();
    final cents = netCents == leftNetCents || netCents + added > leftCents ? leftCents : netCents + added;
    final tax = stated == null ? null : cents - netCents;
    final deductible = deductibleShareOf(taxCents: stated, deductibleCents: l.recoverableTaxCents);
    return PurchaseLineDraft(
      grossCents: cents,
      description: l.description,
      taxCents: tax,
      taxRatePercent: rate,
      recoverableTaxCents: l.recoverableTaxCents == null || tax == null ? null : (tax * (deductible ?? 0) / 100).round(),
      recognitionKind: l.recognitionKind,
      place: l.place,
      item: l.item == null ? null : PurchaseItem(serviceId: l.item!.serviceId, quantity: 0, unit: l.item!.unit),
      quantity: 0,
      unit: l.unit,
      isService: l.isService,
      priceOnly: true,
    );
  }

  PurchaseLineDraft _draft(int cents, double quantity) {
    final l = PurchaseLineDraft.ofLine(line);
    // the whole line, cent for cent as the paper of the bill printed it
    if (cents == line.grossCents && quantity == line.quantity) return l;
    final (rate, stated) = (l.taxRatePercent, l.taxCents);
    // a tax without a rate keeps its part of the amount; a tax nobody stated stays unstated
    final tax = stated == null
        ? null
        : rate == null
        ? _share(stated, BigInt.from(cents), BigInt.from(line.grossCents))
        : billLineAmounts(grossCents: cents, percent: rate, deductiblePct: 100).taxCents;
    final deductible = deductibleShareOf(taxCents: stated, deductibleCents: l.recoverableTaxCents);
    return PurchaseLineDraft(
      grossCents: cents,
      description: l.description,
      taxCents: tax,
      taxRatePercent: rate,
      recoverableTaxCents: l.recoverableTaxCents == null || tax == null ? null : (tax * (deductible ?? 0) / 100).round(),
      recognitionKind: l.recognitionKind,
      place: l.place,
      item: l.item == null ? null : PurchaseItem(serviceId: l.item!.serviceId, quantity: quantity, unit: l.item!.unit),
      quantity: quantity,
      unit: l.unit,
      isService: l.isService,
    );
  }
}

/// The lines of [bill] a new credit note can take back. Each starts with what the bill charges beyond the accepted goods by
/// [match], less what a draft note of the bill already takes off, or, where every piece was accepted, with what its price is
/// above the order; a bill without an order, and every other line, starts at nothing. The applied notes are in [match] already,
/// and lower what is left. [unitStep] leads from the unit of the order to that of the bill.
List<CreditableLine> creditableLinesOf(PurchaseDetail bill, {BillComparison? match, UnitStep? unitStep}) {
  final applied = _Pool([for (final n in bill.creditNotes) if (n.applied) ...n.lines]);
  final repriced = _Prices([for (final n in bill.creditNotes) if (n.applied) ...n.prices]);
  final starts = _Starts(bill, match, unitStep);
  return [for (final l in bill.lines) _creditable(l, applied, repriced, starts)];
}

/// What is left of the line [l] once [applied] and [repriced] took theirs, with the start of a new note from [starts].
CreditableLine _creditable(PurchaseLine l, _Pool applied, _Prices repriced, _Starts starts) {
  final charged = _exact(l.quantity);
  final gone = applied.take(l, charged);
  final left = _max0(charged - gone.quantity);
  final offPrice = repriced.take(l, l.grossCents - gone.cents).grossCents;
  final leftCents = (l.grossCents - gone.cents - offPrice).clamp(0, l.grossCents);
  final net = l.taxCents == null ? l.grossCents : l.grossCents - l.taxCents!;
  final leftNet = _share(net, BigInt.from(leftCents), BigInt.from(l.grossCents));
  return CreditableLine(
    line: l,
    left: left,
    leftCents: leftCents,
    leftNetCents: leftNet,
    start: starts.quantityOf(l, left),
    startNetCents: starts.priceOf(l, leftNet),
    repriced: offPrice > 0,
  );
}

/// What a new credit note of a bill starts with, given out to the lines of the bill in their order.
class _Starts {
  _Starts(PurchaseDetail bill, BillComparison? match, this.unitStep)
    : _lines = match?.lines ?? const [],
      _drafted = _Pool([for (final n in bill.creditNotes) if (_isDraft(n)) ...n.lines]),
      _toReprice = _Prices([for (final n in bill.creditNotes) if (_isDraft(n)) ...n.prices]) {
    for (final c in _lines) {
      final beyond = _beyond[c.line.lineNo] = _max0(c.unmatched - c.line.stillComesAgain);
      // a cent for each line of the bill is how its amounts were rounded, and no price
      if (beyond.isZero && c.priceDifferenceCents > c.proposedParts) _above[c.line.lineNo] = c.priceDifferenceCents;
    }
  }

  final UnitStep? unitStep;
  final List<LineComparison> _lines;
  final _Pool _drafted;
  final _Prices _toReprice;

  /// By the line of the order: the pieces the bill charges beyond the accepted goods, and the cents its price is above.
  final _beyond = <int, ExactQuantity>{};
  final _above = <int, int>{};

  static bool _isDraft(BillCreditNote n) => !n.applied && !n.withdrawn;

  LineComparison? _orderOf(PurchaseLine l) => _lines.where((c) => _sameGoods(c, l)).firstOrNull;

  /// The pieces of [l] a note starts with, at most [left].
  ExactQuantity quantityOf(PurchaseLine l, ExactQuantity left) {
    final order = _orderOf(l)?.line;
    if (order == null) return ExactQuantity.zero;
    final same = order.unit.isEmpty || l.unit.isEmpty || order.unit == l.unit;
    final step = same ? (num: 1, den: 1) : unitStep?.call(order.unit, l.unit);
    final rest = _beyond[order.lineNo]!;
    final wanted = step == null ? null : rest.scaled(step.num, step.den).value;
    if (wanted == null) return ExactQuantity.zero;
    final here = _min(wanted, left);
    // two lines of the bill for the same goods share what is beyond them
    _beyond[order.lineNo] = _max0(rest - (here.scaled(step!.den, step.num, round: true).value ?? rest));
    return _max0(here - _drafted.take(l, here).quantity);
  }

  /// The cents before VAT off the price of [l] a note starts with, at most [leftNet].
  int priceOf(PurchaseLine l, int leftNet) {
    final order = _orderOf(l)?.line;
    final more = _above[order?.lineNo];
    if (order == null || more == null) return 0;
    final here = more < leftNet ? more : leftNet;
    // two lines of the bill for the same goods share this as well
    _above[order.lineNo] = more - here;
    return (here - _toReprice.take(l, l.grossCents).netCents).clamp(0, here);
  }
}

/// Whether [c] compares the goods the bill line [l] charges: the same item, or the same words where neither names one.
bool _sameGoods(LineComparison c, PurchaseLine l) => l.serviceId != null
    ? c.line.serviceId == l.serviceId
    : c.line.serviceId == null && _words(c.line.description) == _words(l.description);

String _words(String text) => text.trim().toLowerCase();

/// What notes took back, given out to the lines of the bill in their order.
class _Pool {
  _Pool(List<CreditedLine> lines) : _rest = [...lines];
  final List<CreditedLine> _rest;

  /// Up to [most] of what was taken back of [l], and its cents.
  ({ExactQuantity quantity, int cents}) take(PurchaseLine l, ExactQuantity most) {
    var (quantity, cents) = (ExactQuantity.zero, 0);
    for (var i = 0; i < _rest.length; i++) {
      final r = _rest[i];
      if (_words(r.description) != _words(l.description) || r.unit != l.unit) continue;
      // a line without a quantity is taken back by its amount: each note says one of it
      final byAmount = l.serviceId == null && l.quantity == 1 && l.unit.isEmpty;
      final part = byAmount
          ? ExactQuantity.parse('1').scaled(r.grossCents, l.grossCents, round: true).value ?? ExactQuantity.zero
          : r.quantity;
      final here = _min(part, _max0(most - quantity));
      if (here.isZero) continue;
      final centsHere = here == part ? r.grossCents : _share(r.grossCents, here.micro, part.micro);
      quantity += here;
      cents += centsHere;
      _rest[i] = (description: r.description, quantity: _max0(r.quantity - here), unit: r.unit, grossCents: r.grossCents - centsHere);
    }
    return (quantity: quantity, cents: cents);
  }
}

/// What notes took off prices, given out to the lines of the bill in their order.
class _Prices {
  _Prices(List<CreditedPrice> prices) : _rest = [...prices];
  final List<CreditedPrice> _rest;

  /// What was taken off the price of [l], up to [most] cents, with its VAT and before it.
  ({int grossCents, int netCents}) take(PurchaseLine l, int most) {
    var (gross, net) = (0, 0);
    for (var i = 0; i < _rest.length; i++) {
      final r = _rest[i];
      if (_words(r.description) != _words(l.description) || r.unit != l.unit) continue;
      final here = r.grossCents < most - gross ? r.grossCents : most - gross;
      if (here <= 0) continue;
      final whole = r.netCents ?? r.grossCents;
      final netHere = _share(whole, BigInt.from(here), BigInt.from(r.grossCents));
      gross += here;
      net += netHere;
      _rest[i] = (description: r.description, unit: r.unit, netCents: whole - netHere, grossCents: r.grossCents - here);
    }
    return (grossCents: gross, netCents: net);
  }
}

/// What is owed once a note of [noteCents] is applied to a bill of which [billLeftCents] is unpaid: the note settles the bill
/// first, and the supplier owes what goes beyond it.
({int billOwesCents, int supplierOwesCents}) afterCreditNote({required int billLeftCents, required int noteCents}) {
  final rest = billLeftCents - noteCents;
  return (billOwesCents: rest > 0 ? rest : 0, supplierOwesCents: rest < 0 ? -rest : 0);
}

/// A supplier's credit note as the form keeps it; it always names its bill.
class SupplierCreditNoteDraft implements PurchaseDraft {
  /// A note of [lines] for the bill [billId], in the currency of that bill.
  SupplierCreditNoteDraft({
    required this.billId,
    required this.supplierId,
    required List<PurchaseLineDraft> lines,
    this.reference = '',
    this.originalDate,
    this.currency,
    this.exchangeRate,
    this.categoryId,
  }) : lines = List.unmodifiable(lines);

  /// A note of [lines] for [bill], with its supplier, currency, rate and category. [businessCurrency] is what a bill without a
  /// currency of its own is in; [exchangeRate] the rate recorded with one that has.
  factory SupplierCreditNoteDraft.forBill(
    PurchaseDetail bill, {
    required List<PurchaseLineDraft> lines,
    required String reference,
    required DateTime? date,
    required String businessCurrency,
    ExchangeRateEntry? exchangeRate,
  }) {
    final currency = bill.summary.currency.toUpperCase();
    return SupplierCreditNoteDraft(
      billId: bill.summary.id,
      supplierId: bill.summary.supplierId,
      lines: lines,
      reference: reference,
      originalDate: date,
      currency: currency.isEmpty || currency == businessCurrency.toUpperCase() ? null : currency,
      exchangeRate: exchangeRate,
      categoryId: bill.summary.categoryId,
    );
  }

  final String billId;
  final String? supplierId;
  final String? currency;
  final ExchangeRateEntry? exchangeRate;
  final String? categoryId;
  @override
  final List<PurchaseLineDraft> lines;
  @override
  final String reference;
  @override
  final DateTime? originalDate;

  @override
  String? get purchaseId => null;
  @override
  int get expectedRevision => 0;
  @override
  PurchaseKind get kind => PurchaseKind.creditNote;
  @override
  String get category => '';
  @override
  DateTime? get dueOn => null;

  /// What the note takes off with its VAT.
  int get grossCents => lines.fold(0, (sum, l) => sum + l.grossCents);

  @override
  Map<String, Object?> toPayload() => {
    'kind': kind.wire,
    'original_document_id': billId,
    'supplier_id': supplierId,
    'original_reference': reference,
    'original_date': originalDate == null ? null : isoDay(originalDate!),
    'lines': [for (final l in lines) l.toJson()],
    'currency': ?currency,
    'exchange_rate': ?exchangeRate?.toJson(),
    'category_id': ?categoryId,
  };
}
