// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sale the card paid that has no receipt. The server lists them with both ways out, each with whether it is open for the
// person who asks and, when it is not, why: finish the sale (the receipt is issued under the draft's own revision), or
// record that the card payment was given back at the terminal, which ends the draft. DesKilo moves no money.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/failure/app_failure.dart' show Refusal;
import 'counter_book.dart';

/// The longest reference of a terminal's slip the server keeps.
const int counterSlipReferenceMaxLength = 200;

/// One way out of a paid sale: open, or closed for the reason the act itself would answer.
class HangingWay {
  const HangingWay({required this.open, this.refusal});

  final bool open;

  /// Why the way is closed; null when it is open, or when a later server gave no reason.
  final Refusal? refusal;

  /// Reads `{open, refusal: {code, message, detail}}`; anything that is not said to be open is closed.
  factory HangingWay.fromJson(JsonReader r) {
    final no = r.objectOrAbsent('refusal');
    final code = no.stringOrNull('code');
    return HangingWay(
      open: r.boolOr('open', fallback: false),
      refusal: code == null ? null : Refusal(code: code, message: no.stringOrNull('message'), details: no.stringOrNull('detail')),
    );
  }
}

/// A sale the card paid that has no receipt yet.
class HangingSale {
  const HangingSale({
    required this.receipt,
    required this.paidMinor,
    required this.leftMinor,
    required this.finish,
    required this.giveBack,
    this.paidAt,
    this.tillName,
  });

  /// The draft as the book shows a receipt: its lines and the card payments on it.
  final CounterBookReceipt receipt;

  /// What the card paid, in minor units.
  final int paidMinor;

  /// What is still to be paid before the sale can be finished; null when the server did not say.
  final int? leftMinor;
  final DateTime? paidAt;
  final String? tillName;
  final HangingWay finish;
  final HangingWay giveBack;

  String get id => receipt.id;

  /// The sale was ended and a card payment came after it: it is only given back.
  bool get ended => receipt.state == 'ended';

  factory HangingSale.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_hanging_receipts');
    final id = r.string('receipt_id');
    return HangingSale(
      paidMinor: r.integer('paid_minor'),
      leftMinor: r.intOrNull('left_minor'),
      paidAt: r.dateTimeOrNull('paid_at'),
      tillName: r.stringOrNull('till_name'),
      finish: HangingWay.fromJson(r.objectOrAbsent('finish')),
      giveBack: HangingWay.fromJson(r.objectOrAbsent('give_back')),
      receipt: CounterBookReceipt(
        id: id,
        kind: 'sale',
        state: r.string('state'),
        currency: r.string('currency'),
        totalMinor: r.integer('total_minor'),
        taxMinor: 0,
        revision: r.integer('revision'),
        tillId: r.stringOrNull('till_id'),
        lines: r.objects('lines', (l) => _line(id, l)),
        tenders: [for (final (i, t) in r.objects('cards', (t) => t).indexed) _card(i + 1, t)],
      ),
    );
  }

  /// A line of the draft as the list names it: what was sold, how much and for how much.
  static CounterBookLine _line(String receiptId, JsonReader r) {
    final no = r.integer('line_no');
    return CounterBookLine(
      id: '$receiptId-$no',
      lineNo: no,
      label: r.stringOr('description'),
      quantity: r.stringOr('quantity'),
      unit: '',
      grossMinor: r.integer('gross_minor'),
      goods: false,
    );
  }

  /// A card payment of the draft, open or accepted.
  static CounterBookTender _card(int part, JsonReader r) => CounterBookTender(
    id: r.string('tender_id'),
    part: part,
    kind: 'card',
    amountMinor: r.integer('amount_minor'),
    state: r.string('state'),
    reconciliation: r.stringOrNull('reconciliation'),
    providerRef: r.stringOr('provider_ref'),
  );
}

/// The paid sales without a receipt on the server, and the way out that gives the card payment back. The other way,
/// finishing the sale, is the till's own finalize.
abstract interface class CounterHangingPort {
  /// The sales the card paid that have no receipt, the oldest first.
  Future<List<HangingSale>> hanging(String workspaceId);

  /// Records that the card payment of [receiptId] was given back at the terminal under [reference], and ends the draft;
  /// answers what was given back, in minor units. [approvalId] is a second person's approval, where the business asks.
  Future<int> giveBack(String workspaceId, {required String requestId, required String receiptId, required String reference, String? approvalId});
}
