// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- what the till shows (the basket, its price, a sale made, the refusal of the last act) and the two refusals the till
// says by itself. Kept apart from the session that changes it so the parts that serve it (the offline selling, #4373) can read
// and show it without importing the session back.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../core/failure/app_failure.dart' show TypedRefusal;
import '../domain/counter_book.dart' show TenderKind;
import '../domain/counter_till.dart';

/// What the till shows: the basket, its price, a sale made, or the refusal of the last act.
@immutable
class TillState {
  const TillState({this.lines = const [], this.draft, this.sold, this.busy = false, this.problem, this.change, this.unconfirmed = false, this.card, this.cardUnknown = false, this.cardPaid = false, this.soldCash = false, this.voucherMinor = 0});

  final List<TillLine> lines;
  final TillDraft? draft;
  final TillSold? sold;
  final bool busy;

  /// The error of the last act, as the server (or the client's own check) raised it; null when it went through.
  final Object? problem;

  /// The change due on the sale just made, in minor units.
  final int? change;

  /// The sale was sent and its answer did not come: it may have been made. Nothing else is done to the basket until the
  /// sale is confirmed (sent again under the same request id, which the server answers with the sale it made).
  final bool unconfirmed;

  /// #4185 -- the card authorization asked of the terminal for this sale, while its answer is awaited.
  final TillCardAsked? card;

  /// #4185 -- the terminal's answer was lost: the card is never asked again for this sale; someone who may see the
  /// finances settles it from the receipts, where the sale is completed once.
  final bool cardUnknown;

  /// The terminal accepted the card of this sale and the sale has no receipt yet: the money is taken and the sale is kept,
  /// to be finished here or from the receipts. The next customer never waits for it.
  final bool cardPaid;

  /// #4368 -- the sale just made took cash: the drawer an attached printer drives opens for it.
  final bool soldCash;

  /// What the meal vouchers handed over for this sale are worth, in minor units; zero for none.
  final int voucherMinor;

  /// What the vouchers pay of the basket as it is priced now: never more than it comes to, as nothing is given back on them.
  int get voucherPaysMinor => math.min(voucherMinor, draft?.totals.grossMinor ?? 0);

  /// What is left to pay in cash or by card, once the vouchers are taken off; null while there is no price.
  int? get toPayMinor => switch (draft) {
    final d? => d.totals.grossMinor - voucherPaysMinor,
    null => null,
  };

  /// The vouchers of the sale as its tender; empty for none.
  List<TillTender> get voucherTenders => [
    if (voucherPaysMinor > 0) TillTender(kind: TenderKind.mealVoucher.wire, amountMinor: voucherPaysMinor),
  ];

  /// The same state with vouchers worth [minor] beside the ones already there; null where there is no price or more than is
  /// left to pay is handed over, as nothing is given back on a voucher.
  TillState? withMoreVouchers(int minor) => switch (toPayMinor) {
    final left? when minor > 0 && minor <= left => withVoucher(voucherPaysMinor + minor),
    _ => null,
  };

  bool get empty => lines.isEmpty;

  TillState copyWith({
    List<TillLine>? lines,
    TillDraft? Function()? draft,
    TillSold? Function()? sold,
    bool? busy,
    Object? Function()? problem,
    int? Function()? change,
  }) => TillState(
    lines: lines ?? this.lines,
    draft: draft == null ? this.draft : draft(),
    sold: sold == null ? this.sold : sold(),
    busy: busy ?? this.busy,
    problem: problem == null ? this.problem : problem(),
    change: change == null ? this.change : change(),
    unconfirmed: unconfirmed,
    card: card,
    cardUnknown: cardUnknown,
    cardPaid: cardPaid,
    soldCash: soldCash,
    voucherMinor: voucherMinor,
  );

  /// The same state with the card asked of the terminal set (null: none asked, and none paid).
  TillState withCard(TillCardAsked? asked) => _with(card: () => asked, cardPaid: asked != null && cardPaid);

  /// The same state with the terminal's answer marked as lost, or not.
  TillState withCardUnknown({required bool value}) => _with(cardUnknown: value);

  /// The same state with the card marked as accepted by the terminal while the sale has no receipt, or not.
  TillState withCardPaid({required bool value}) => _with(cardPaid: value);

  /// #4368 -- the same state with the sale just made marked as taking cash, or not.
  TillState withSoldCash({required bool value}) => _with(soldCash: value);

  /// The same state with meal vouchers worth [minor] handed over, zero for none.
  TillState withVoucher(int minor) => _with(voucherMinor: minor);

  /// The same state with the sale marked as waiting to be confirmed, or not.
  TillState withUnconfirmed({required bool value}) => _with(unconfirmed: value);

  /// The same basket and sale with another standing of its payment.
  TillState _with({bool? unconfirmed, TillCardAsked? Function()? card, bool? cardUnknown, bool? cardPaid, bool? soldCash, int? voucherMinor}) => TillState(
    lines: lines,
    draft: draft,
    sold: sold,
    busy: busy,
    problem: problem,
    change: change,
    unconfirmed: unconfirmed ?? this.unconfirmed,
    card: card == null ? this.card : card(),
    cardUnknown: cardUnknown ?? this.cardUnknown,
    cardPaid: cardPaid ?? this.cardPaid,
    soldCash: soldCash ?? this.soldCash,
    voucherMinor: voucherMinor ?? this.voucherMinor,
  );
}

/// The cash given is less than the total: said by the till itself before anything is sent.
class TillCashShort implements Exception {
  const TillCashShort();
}

/// #4185 -- the terminal declined the card: nothing was taken, the sale is still to be paid.
class TillCardDeclined implements TypedRefusal {
  const TillCardDeclined();
}

/// #4478 -- a deposit is not taken back while the till sells offline: the server decides it, and only online.
class TillReturnOffline implements TypedRefusal {
  const TillReturnOffline();
}

/// #4939 -- the basket cannot be sold offline as it is: [line] (its name) needs the connection, or, when null, the sale's
/// customer or note does. Nothing is sold or kept; the basket stays for when the connection is back.
class TillNeedsConnection implements TypedRefusal {
  const TillNeedsConnection([this.line]);

  final String? line;
}

/// A pass among the lines and a customer who left: it is said before anything is paid, as the server refuses it (DKO07 holder_left).
class TillPassHolderLeft implements TypedRefusal {
  const TillPassHolderLeft();
}

/// A weighed or counted line was rung up without a quantity above zero: the till asks for the weight first.
class TillQuantityMissing implements TypedRefusal {
  const TillQuantityMissing();
}

/// The server's draft does not describe the basket on the screen: it is not sold.
class TillDraftMismatch implements Exception {
  const TillDraftMismatch();
}
