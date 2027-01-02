// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4185 (CS2) -- the counter's book: the receipts a till made, as the screen that corrects them needs them. A sale is
// never edited: a correction is a NEW receipt that cites it (`counter_receipt_correct_v1`), money given back is a refund
// of that correction (`counter_refund_v1`), and goods taken back are a return of that correction (`counter_goods_return_v1`).
// Each is its own authorized act with what is left of it named here; the server enforces every bound again. A card
// authorization whose answer was lost waits here, with its reference, for someone who may see the finances to settle it
// (`counter_tender_resolve_v1`); a sale the card paid that has no receipt has its own list (counter_hanging.dart). Amounts are MINOR units; quantities exact decimal text.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'till_quantity.dart';

export 'till_in_returns.dart';
export 'till_sales_left_out.dart';

/// The longest reason a correction or a return carries.
// not-mirrored: the server cuts a longer reason to 200 characters (left()), it does not refuse it
const int counterReasonMaxLength = 200;
final RegExp _shape = RegExp(r'^[0-9]{1,12}(\.[0-9]{1,6})?$');

/// [text] (an exact quantity) in millionths; 0 when it is not one.
int counterQuantityUnits(String text) {
  final t = text.trim();
  if (!_shape.hasMatch(t)) return 0;
  final parts = t.split('.');
  final fraction = (parts.length == 2 ? parts[1] : '').padRight(tillQuantityDecimals, '0');
  return int.parse(parts[0]) * tillQuantityScale + int.parse(fraction);
}

/// The shortest exact text of [units] millionths (never below zero).
String counterQuantityText(int units) {
  final u = units < 0 ? 0 : units;
  final whole = u ~/ tillQuantityScale;
  final fraction = (u % tillQuantityScale).toString().padLeft(tillQuantityDecimals, '0').replaceFirst(RegExp(r'0+$'), '');
  return fraction.isEmpty ? '$whole' : '$whole.$fraction';
}

/// What was taken back already of a line of a correction, in the unit of the line (#5918).
class CounterGoodsBack {
  const CounterGoodsBack({required this.lineId, required this.quantity});

  factory CounterGoodsBack.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_goods_taken_back_v1');
    return CounterGoodsBack(lineId: r.string('line_id'), quantity: counterQuantityText(counterQuantityUnits(r.stringOr('quantity', '0'))));
  }

  final String lineId;
  final String quantity;
}

/// A line of a receipt as it was frozen.
class CounterBookLine {
  const CounterBookLine({
    required this.id,
    required this.lineNo,
    required this.label,
    required this.quantity,
    required this.unit,
    required this.grossMinor,
    required this.goods,
    this.correctsLineId,
    this.pieces = const [],
  });

  final String id;
  final int lineNo;
  final String label;

  /// The exact quantity text the receipt froze.
  final String quantity;
  final String unit;
  final int grossMinor;

  /// A goods line: it left through the stock, and only goods lines are taken back.
  final bool goods;

  /// The original line a correction line credits.
  final String? correctsLineId;

  /// #4372 -- the tags of the pieces the line sold, as the receipt froze them; a piece comes back by its tag.
  final List<String> pieces;

  factory CounterBookLine.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_receipt_lines');
    final frozen = r.objectOrAbsent('frozen');
    final commercial = frozen.objectOrAbsent('commercial');
    return CounterBookLine(
      id: r.string('id'),
      lineNo: r.intOrNull('line_no') ?? 0,
      label: frozen.stringOr('label'),
      quantity: commercial.stringOr('quantity', '0'),
      unit: commercial.objectOrAbsent('unit').stringOr('code'),
      grossMinor: r.intOrNull('gross_minor') ?? 0,
      // #4478: a returned deposit is goods that came back, not goods to take back again
      goods: frozen.stringOr('supply') == 'goods' && !frozen.isTrue('returned'),
      correctsLineId: r.stringOrNull('corrects_line_id'),
      pieces: [
        for (final t in frozen.listOrAbsent('tracks'))
          if (JsonReader.of(t, context: 'counter_receipt_lines.tracks') case final tr when tr.stringOr('kind') == 'piece' && tr.stringOr('code').isNotEmpty)
            tr.stringOr('code'),
      ],
    );
  }
}

/// What a tender was paid with; the wire word is read once, here. A word from the future is [unknown]: shown as it
/// came, never counted as cash or card.
enum TenderKind {
  cash('cash'),
  card('card'),

  /// A meal voucher: nothing is given back as change on it, and the company behind it pays it later.
  mealVoucher('meal_voucher'),
  other('other'),
  unknown('unknown');

  const TenderKind(this.wire);

  final String wire;

  static TenderKind of(String wire) => values.firstWhere((k) => k.wire == wire, orElse: () => unknown);
}

/// Where a tender stands; a word from the future is [unknown], the neutral state that is settled by hand.
enum TenderState {
  recorded('recorded'),
  requested('requested'),
  accepted('accepted'),
  refused('refused'),
  unknown('unknown');

  const TenderState(this.wire);

  final String wire;

  static TenderState of(String wire) => values.firstWhere((s) => s.wire == wire, orElse: () => unknown);
}

/// A tender of a receipt. A card tender moves `requested` -> `accepted` | `refused` | `unknown`; cash and other are
/// recorded `accepted` by the sale itself.
class CounterBookTender {
  const CounterBookTender({
    required this.id,
    required this.part,
    required this.kind,
    required this.amountMinor,
    required this.state,
    this.reconciliation,
    this.providerKey = '',
    this.providerRef = '',
    this.cashGivenMinor,
    this.changeMinor,
  });

  final String id;
  final int part;

  /// #4971 -- for a cash tender, the cash handed over and the change given back; null where the till did not say.
  final int? cashGivenMinor;
  final int? changeMinor;

  /// `cash`, `card`, `meal_voucher` or `other`.
  final String kind;
  final int amountMinor;

  /// `recorded`, `requested`, `unknown`, `accepted` or `refused`.
  final String state;

  /// `needed` (accepted for an offer that moved) or `done`; null otherwise.
  final String? reconciliation;

  /// The key the authorization was asked under: what the terminal's journal is searched for.
  final String providerKey;
  final String providerRef;

  /// The kind as an enum; a kind from the future reads as [TenderKind.unknown].
  TenderKind get tenderKind => TenderKind.of(kind);

  /// The state as an enum; a state from the future reads as [TenderState.unknown].
  TenderState get tenderState => TenderState.of(state);

  /// The answer has not been recorded, or was lost: it is settled, never asked again.
  bool get open => tenderKind == TenderKind.card && (tenderState == TenderState.requested || tenderState == TenderState.unknown);
  bool get needsReconciliation => state == 'accepted' && reconciliation == 'needed';

  /// Money taken that settles the sale.
  bool get settles => state == 'accepted' && reconciliation != 'needed';

  factory CounterBookTender.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_tenders');
    return CounterBookTender(
      id: r.string('id'),
      part: r.intOrNull('part') ?? 1,
      kind: r.string('kind'),
      amountMinor: r.intOrNull('amount_minor') ?? 0,
      state: r.string('state'),
      reconciliation: r.stringOrNull('reconciliation'),
      providerKey: r.stringOr('provider_key'),
      providerRef: r.stringOr('provider_ref'),
      cashGivenMinor: r.intOrNull('cash_given_minor'),
      changeMinor: r.intOrNull('change_minor'),
    );
  }
}

/// A receipt of the counter: a sale, a correction of a sale, or a draft whose card authorization is still open.
class CounterBookReceipt {
  const CounterBookReceipt({
    required this.id,
    required this.kind,
    required this.state,
    required this.currency,
    required this.totalMinor,
    required this.taxMinor,
    required this.revision,
    required this.lines,
    required this.tenders,
    this.number = '',
    this.finalizedAt,
    this.correctsId,
    this.reason = '',
    this.tillId,
    this.refundedMinor = 0,
    this.refundedVoucherMinor = 0,
    this.returned = const {},
  });

  final String id;

  /// `sale` or `correction`.
  final String kind;

  /// `draft`, `finalized`, or `ended`: a draft whose card payment was given back, never a sale.
  final String state;
  final String currency;
  final int totalMinor;
  final int taxMinor;
  final int revision;
  final List<CounterBookLine> lines;
  final List<CounterBookTender> tenders;
  final String number;
  final DateTime? finalizedAt;

  /// The sale a correction credits.
  final String? correctsId;

  /// Why a correction was made, as it was frozen.
  final String reason;

  /// The till the sale was made at, where the till sessions run: a cash refund comes out of its drawer.
  final String? tillId;

  /// What was given back against this correction, in minor units.
  final int refundedMinor;

  /// What of it went back to the meal vouchers of the sale.
  final int refundedVoucherMinor;

  /// What meal vouchers paid of this sale.
  int get voucherMinor => tenders.where((t) => t.tenderKind == TenderKind.mealVoucher && t.settles).fold(0, (a, t) => a + t.amountMinor);

  /// Per goods line of this correction, the quantity already taken back (exact text).
  final Map<String, String> returned;

  bool get isSale => kind == 'sale';
  bool get isCorrection => kind == 'correction';

  /// #4970 -- a payment of an invoice taken at the till; #5031 -- with [correctsId] set, the reversal of one.
  bool get isPayment => kind == 'payment';

  /// Below zero for a receipt that gives a payment of an invoice back: it is stored above zero, the minus is taken when read.
  int get direction => isPayment && correctsId != null ? -1 : 1;
  bool get finalized => state == 'finalized';

  /// What is still to be refunded against this correction.
  int get refundLeftMinor => isCorrection ? (totalMinor - refundedMinor).clamp(0, totalMinor) : 0;

  /// What of goods line [line] of this correction is still to be taken back.
  String returnLeft(CounterBookLine line) =>
      counterQuantityText(counterQuantityUnits(line.quantity) - counterQuantityUnits(returned[line.id] ?? '0'));

  /// The card authorizations whose answer is not known.
  List<CounterBookTender> get openAuthorizations => [for (final t in tenders) if (t.open) t];

  /// The accepted card tenders that wait for a reconciliation.
  List<CounterBookTender> get toReconcile => [for (final t in tenders) if (t.needsReconciliation) t];

  factory CounterBookReceipt.fromJson(
    Object? json, {
    required List<CounterBookLine> lines,
    required List<CounterBookTender> tenders,
    String? tillId,
    ({int all, int toVouchers}) refunded = (all: 0, toVouchers: 0),
    Map<String, String> returned = const {},
  }) {
    final r = JsonReader.of(json, context: 'counter_receipts');
    final frozen = r.objectOrAbsent('frozen');
    final totals = frozen.objectOrAbsent('totals');
    return CounterBookReceipt(
      id: r.string('id'),
      kind: r.string('kind'),
      state: r.string('state'),
      currency: r.stringOr('currency'),
      totalMinor: r.intOrNull('total_minor') ?? int.tryParse(totals.stringOr('gross_minor')) ?? 0,
      taxMinor: r.intOrNull('tax_minor') ?? int.tryParse(totals.stringOr('tax_minor')) ?? 0,
      revision: r.intOrNull('revision') ?? 1,
      lines: lines,
      tenders: tenders,
      number: r.stringOr('number'),
      finalizedAt: r.dateTimeOrNull('finalized_at'),
      correctsId: r.stringOrNull('corrects_receipt_id'),
      reason: frozen.objectOrAbsent('corrects').stringOr('reason'),
      tillId: tillId,
      refundedMinor: refunded.all,
      refundedVoucherMinor: refunded.toVouchers,
      returned: returned,
    );
  }
}

/// The book as the screen reads it: the receipts, newest first, and what each sale has left to correct.
class CounterBook {
  const CounterBook(this.receipts);

  final List<CounterBookReceipt> receipts;

  /// The drafts whose card authorization waits for an answer or a reconciliation, or has no receipt yet.
  List<CounterBookReceipt> get waiting => [
    for (final r in receipts)
      if (r.state == 'draft' && r.tenders.any((t) => t.kind == 'card' && t.state != 'refused')) r,
  ];

  List<CounterBookReceipt> get issued => [for (final r in receipts) if (r.finalized) r];

  CounterBookReceipt? byId(String id) {
    for (final r in receipts) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// What of [correction] can still go back to the meal vouchers of its sale, and what another way: each at most what was paid
  /// that way and not given back yet. Null where no voucher paid the sale.
  ({int voucher, int otherwise})? voucherSplitOf(CounterBookReceipt correction) {
    final sale = byId(correction.correctsId ?? '');
    final paid = sale?.voucherMinor ?? 0;
    if (sale == null || paid == 0) return null;
    final back = [for (final r in receipts) if (r.isCorrection && r.correctsId == sale.id) r];
    final toVoucher = back.fold(0, (a, r) => a + r.refundedVoucherMinor);
    final otherwise = back.fold(0, (a, r) => a + r.refundedMinor) - toVoucher;
    int left(int most) => most.clamp(0, correction.refundLeftMinor);
    return (voucher: left(paid - toVoucher), otherwise: left(sale.totalMinor - paid - otherwise));
  }

  /// What of [line] of a sale is still to be corrected: its quantity less every correction of it.
  String leftOf(CounterBookLine line) {
    var units = counterQuantityUnits(line.quantity);
    for (final r in receipts) {
      if (!r.isCorrection || !r.finalized) continue;
      for (final l in r.lines) {
        if (l.correctsLineId == line.id) units -= counterQuantityUnits(l.quantity);
      }
    }
    return counterQuantityText(units);
  }
}

/// One line of a correction or a return: the line it names and the exact quantity.
class CounterBookQuantity {
  const CounterBookQuantity({required this.lineId, required this.quantity, this.pieces = const []});

  final String lineId;
  final String quantity;

  /// #4372 -- the tags of the pieces that come back; a line of pieces names as many as its quantity.
  final List<String> pieces;

  Map<String, Object?> toJson() => {
    'corrects_line_id': lineId,
    'quantity': quantity,
    if (pieces.isNotEmpty) 'units': [for (final t in pieces) {'tag': t}],
  };
}

/// One part of a refund: `cash` (out of a drawer: the till where sessions run), `meal_voucher` or `other`.
class CounterRefundPart {
  const CounterRefundPart({required this.kind, required this.amountMinor, this.tillId});

  final String kind;
  final int amountMinor;
  final String? tillId;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'amount_minor': amountMinor,
    if (tillId != null) 'till_id': tillId,
  };
}

/// What a typed quantity of a correction or a return is, against what is [left].
enum CounterQuantityCheck { ok, empty, invalid, beyond }

/// [typed] as a correction or return quantity: nothing typed is not a line of it, a quantity must be exact and above
/// zero, and never above [left].
CounterQuantityCheck counterQuantityCheck(String typed, String left) {
  if (typed.trim().isEmpty) return CounterQuantityCheck.empty;
  final q = tillQuantityOf(typed);
  if (q == null) return CounterQuantityCheck.invalid;
  return counterQuantityUnits(q) > counterQuantityUnits(left) ? CounterQuantityCheck.beyond : CounterQuantityCheck.ok;
}

/// What a typed refund is, against what the correction has [leftMinor].
enum CounterRefundCheck { ok, invalid, beyond }

CounterRefundCheck counterRefundCheck(int? amountMinor, int leftMinor) {
  if (amountMinor == null || amountMinor <= 0) return CounterRefundCheck.invalid;
  return amountMinor > leftMinor ? CounterRefundCheck.beyond : CounterRefundCheck.ok;
}

/// How often the till drawer's terminal console reads the open draft again: a tap on a terminal shows within moments,
/// for one small read.
const Duration terminalConsoleBeat = Duration(seconds: 2);

/// The counter's book on the server. Every write goes under a request id: the same id again answers what it did.
abstract interface class CounterBookPort {
  Future<CounterBook> book(String workspaceId);

  /// The business's newest open draft with its lines -- what a terminal is ringing up now, as the server priced it; null
  /// when no sale is open.
  Future<CounterBookReceipt?> openDraft(String workspaceId);

  /// A correction of sale [originalId]: a new receipt; answers its number.
  Future<String> correct(String workspaceId, {required String requestId, required String originalId, required List<CounterBookQuantity> lines, required String reason});

  /// Money given back against correction [correctionId].
  /// [approvalId] is the approval of a second person, where the business asked for one.
  Future<void> refund(String workspaceId, {required String requestId, required String correctionId, required List<CounterRefundPart> parts, String? approvalId});

  /// Goods of correction [correctionId] taken back into stock.
  Future<void> returnGoods(String workspaceId, {required String requestId, required String correctionId, required List<CounterBookQuantity> lines});

  /// The terminal's or the provider's answer to an open authorization: `accepted`, `refused` or `unknown`.
  Future<void> resolveTender(String workspaceId, {required String requestId, required String tenderId, required String outcome, required String providerRef});

  /// Money accepted for an offer that moved, reconciled explicitly.
  Future<void> reconcileTender(String workspaceId, {required String requestId, required String tenderId});
}

/// The receipt as text, to share: what the frozen document says, nothing recomputed. [money], [quantity] and [time] write
/// an amount, what a line sold and the moment it was issued as the page does.
String counterReceiptText(
  CounterBookReceipt r, {
  required ({String title, String total, String tax}) words,
  required String Function(int minor) money,
  required String Function(CounterBookLine line) quantity,
  required String Function(DateTime at) time,
}) {
  final out = StringBuffer()
    ..writeln(words.title)
    ..writeln(r.number);
  if (r.finalizedAt case final at?) out.writeln(time(at));
  for (final l in r.lines) {
    out.writeln('${quantity(l)} ${l.label}  ${money(l.grossMinor)}'.replaceAll(RegExp(' +'), ' '));
  }
  out.writeln('${words.total} ${money(r.direction * r.totalMinor)}');
  // a payment of an invoice has no tax of its own: it stood on the invoice
  if (!r.isPayment) out.writeln('${words.tax} ${money(r.taxMinor)}');
  return out.toString().trimRight();
}
