// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the till's basket and its one sale. The session holds what the operator rang up (items and exact
// quantities), has the server price it after every change (a draft under a request id of its own), and makes the sale
// in ONE command that numbers the receipt and takes the tender. It prices nothing itself and keeps no second sale path:
// a refusal is the server's, kept as it came so the screen can say it in words.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/net/net_timeouts.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/counter_book.dart' show TenderKind;
import '../domain/counter_till.dart';
import '../domain/till_attempt.dart';
import '../domain/till_basket.dart';
import '../domain/till_keypad.dart';
import '../domain/till_quantity.dart';
import '../domain/till_sale_cancel.dart';
import 'till_card_flow.dart';
import 'till_offline_controller.dart';
import 'till_offline_mode.dart';
import 'till_state.dart';

export 'till_state.dart';

class TillSession {
  TillSession({required this.port, required this.workspaceId, String Function()? requestIds, this.callTimeout = NetTimeouts.request, this.passes = _noPasses})
    : _requestIds = requestIds ?? newRequestId;
  static Set<String> _noPasses() => const {};

  /// The items whose sale hands a pass to the customer.
  final Set<String> Function() passes;

  final TillPort port;
  final String workspaceId;
  final String Function() _requestIds;

  /// How long one call to the server may take: a call that hangs is a problem to retry, not a till that waits forever.
  final Duration callTimeout;

  /// The state the screen listens to.
  final ValueNotifier<TillState> state = ValueNotifier(const TillState());

  /// The till the sales are made on: set by the screen when the business runs till sessions, null otherwise (a sale then
  /// carries no till). The cashier's choice among several open tills stays here while the basket is being served.
  final ValueNotifier<String?> chosenTill = ValueNotifier(null);
  String? tillId;

  /// #4955 -- the currency the till sells in: a draft priced in another is not this basket's price. Null: not checked.
  String? currency;

  /// #4583 -- the customer's note the receipt prints: kept with the basket and sent with every draft; empty for none.
  final ValueNotifier<String> note = ValueNotifier('');

  /// #4583 -- the member the sale is made to, sent with every draft like the note; null for nobody named.
  final ValueNotifier<TillCustomer?> customer = ValueNotifier(null);

  /// #4373 -- selling offline: what the till shows of it, and what it needs to do it (no kit: the business sells online only).
  late final _host = _Host(this);
  late final TillOfflineController _offlineMode = TillOfflineController(_host);
  late final TillCardFlow _card = TillCardFlow(_host);
  ValueNotifier<TillOfflineStatus> get offline => _offlineMode.status;
  void configureOffline(TillOfflineKit? kit, {String? sessionId}) => _offlineMode.configure(kit, sessionId: sessionId);
  Future<void> cacheOfflinePrices(List<TillKey> keys) => _offlineMode.cachePrices(keys);
  Future<void> reconnect({bool force = false}) => _offlineMode.reconnect(force: force);
  void dismissOfflineReport() => _offlineMode.dismissReport();
  Future<void> discardOfflineStore({String? decidedBy}) => _offlineMode.discardStore(decidedBy: decidedBy);
  Future<void> repairOfflineStore({String? decidedBy}) => _offlineMode.repairStore(decidedBy: decidedBy);
  Future<void> readOfflineStoreAgain() => _offlineMode.readAgain();

  /// Every act runs after the one before it: two taps never send the same receipt and revision, and the answer of a sale
  /// is never dropped for a tap that came after it.
  Future<void> _tail = Future.value();
  int _queued = 0;
  bool _disposed = false;

  TillAttempt? _draftAttempt;
  TillAttempt? _finalAttempt;

  /// Which sales had an answer that did not come.
  final _sent = SentRequests();
  List<TillTender>? _tenders;
  int _givenMinor = 0;

  /// The last draft the server answered: the receipt a new pricing continues, and (#4575) the one a discount approval names.
  TillDraft? _last;
  TillDraft? get lastDraft => _last;
  TillState get _now => state.value;

  void _set(TillState next) {
    if (!_disposed) state.value = next;
  }

  Future<void> _serial(Future<void> Function() work) {
    _queued++;
    _set(_now.copyWith(busy: true));
    final done = _tail.then((_) => work());
    // #5150 -- the caller of [work] is answered by `done`; the tail only keeps the queue moving, and says what broke it.
    _tail = done.catchError((Object e, StackTrace st) {
      TraceLogger.instance.warn('till', 'queued till step failed', error: e, stackTrace: st);
    });
    return done.whenComplete(() {
      if (--_queued == 0) _set(_now.copyWith(busy: false));
    });
  }

  /// #4476 -- the receipt of the last sale this till made, kept past the next customer: what Reprint prints again.
  String? lastSold;

  /// Whether the basket may still be changed: not once it is sold, and not while a sale is waiting to be confirmed.
  bool get _open => _now.sold == null && !_now.unconfirmed && _now.card == null;

  /// Rings up [quantity] (one by default) of [itemId]: a new line, or more on the line it already has. [ageConfirmed] is
  /// the age the operator confirmed for the line; [deposit] is the item whose deposit goes with it, as a line that
  /// follows this one's quantity. A quantity that is not exact and above zero rings up nothing and says so. #4574: a
  /// weighed item sold by price keeps the amount asked ([askedMinor]) on its new line; added to a line it is more weight.
  Future<void> add({
    required String itemId,
    required String name,
    required String unit,
    String quantity = '1',
    int? ageConfirmed,
    int? askedMinor,
    ({String itemId, String name, String unit})? deposit,
  }) => _serial(() {
    final q = tillQuantityOf(quantity);
    if (!_open) return Future.value();
    if (q == null) {
      _set(_now.copyWith(problem: () => const TillQuantityMissing()));
      return Future.value();
    }
    final lines = tillLinesWithItem(_now.lines, (itemId: itemId, name: name, unit: unit, quantity: q, ageConfirmed: ageConfirmed, askedMinor: askedMinor, deposit: deposit));
    return lines == null ? Future.value() : _price(lines);
  });

  /// #4436 -- rings up the piece tagged [tag] of [itemId]: a new line naming it, or one more named piece on the item's
  /// line. The same piece twice is refused here: it is one piece, sold once.
  Future<void> addPiece({required String itemId, required String name, required String unit, required String tag, required String twice}) =>
      _serial(() {
        if (!_open) return Future.value();
        final lines = tillLinesWithPiece(_now.lines, itemId: itemId, name: name, unit: unit, tag: tag);
        if (lines == null) {
          _set(_now.copyWith(problem: () => twice));
          return Future.value();
        }
        return _price(lines);
      });

  /// #4372 -- rings up one of [itemId] from [lot] (a tag on the batch): one more on the item's line of that batch, or a
  /// new line sold from it.
  Future<void> addLot({required String itemId, required String name, required String unit, required TillLot lot}) => _serial(() {
    if (!_open) return Future.value();
    final lines = tillLinesWithLot(_now.lines, itemId: itemId, name: name, unit: unit, lot: lot);
    return lines == null ? Future.value() : _price(lines);
  });

  /// Sets the quantity of line [index] to [typed]; false when it is not an exact quantity above zero. The deposit line
  /// that belongs to it follows.
  Future<bool> setQuantity(int index, String typed) async {
    final q = tillQuantityOf(typed);
    if (q == null || index < 0 || index >= _now.lines.length) return false;
    await _serial(() {
      if (!_open || index >= _now.lines.length) return Future.value();
      return _price(tillLinesWithQuantity(_now.lines, index, q));
    });
    return true;
  }

  /// #4476 -- line [index] at [price] for [reason], or [discount] % off (#4575: approved above the limit), or (both null) at the item's price; false if not exact.
  Future<bool> setPricing(int index, {String? price, String? reason, String? reasonCode, String? discount, ({String id, String by})? approval}) async {
    final p = price == null ? null : tillMillionths(price);
    final d = discount == null ? null : tillMillionths(discount);
    if ((price != null && (p == null || p < 0)) || (discount != null && (d == null || d <= 0)) || index < 0 || index >= _now.lines.length) {
      return false;
    }
    await _serial(() {
      if (!_open || index >= _now.lines.length) return Future.value();
      final lines = [..._now.lines];
      lines[index] = lines[index].withPricing(
        price: p == null ? null : tillDecimalText(p),
        reason: reason?.trim(), reasonCode: reasonCode, discount: d == null ? null : tillDecimalText(d),
        discountApproval: approval?.id, discountApprovedBy: approval?.by,
      );
      return _price(lines);
    });
    return true;
  }

  /// #4366 -- line [index] sold from [lot], or (null) the first to expire; a line of named pieces keeps their lots.
  Future<void> setLot(int index, TillLot? lot) => _serial(() {
    if (!_open || index < 0 || index >= _now.lines.length || _now.lines[index].pieces.isNotEmpty) return Future.value();
    final lines = [..._now.lines];
    lines[index] = lines[index].withLot(lot);
    return _price(lines);
  });

  /// #4478 -- [quantity] of the deposit item [itemId] brought back, taken off the sale; never offline (the server decides it).
  Future<void> addReturn({required String itemId, required String name, required String unit, String quantity = '1'}) => _serial(() {
    final q = tillQuantityOf(quantity);
    if (!_open) return Future.value();
    final lines = q == null ? null : tillLinesWithReturn(_now.lines, itemId: itemId, name: name, unit: unit, quantity: q);
    if (lines == null || offline.value.active) {
      _set(_now.copyWith(problem: () => q == null ? const TillQuantityMissing() : const TillReturnOffline()));
      return Future.value();
    }
    return _price(lines);
  });

  /// Takes line [index] out; a line's deposit goes with it.
  Future<void> remove(int index) => _serial(() {
    if (!_open || index < 0 || index >= _now.lines.length) return Future.value();
    return _price(tillLinesWithout(_now.lines, index));
  });

  /// #4583 -- sets the customer's note: the basket is priced again with it, so the receipt carries it. Not once the
  /// basket is sold or sent, and not while the till sells offline (an offline sale keeps no note).
  Future<void> setNote(String text) => _serial(() {
    final next = text.trim();
    if (!_open || _offlineMode.status.value.active || next == note.value) return Future.value();
    note.value = next;
    return _now.lines.isEmpty ? Future.value() : _price(_now.lines);
  });

  /// #4583 -- names the sale's customer (null: nobody), under the note's rules: priced again, not once sold, not offline.
  Future<void> setCustomer(TillCustomer? who) => _serial(() {
    if (!_open || _offlineMode.status.value.active || who == customer.value) return Future.value();
    customer.value = who;
    return _now.lines.isEmpty ? Future.value() : _price(_now.lines);
  });

  /// Prices the basket again as it is: the retry of a pricing that failed, under the request id it already had.
  Future<void> retry() => _serial(() => _open ? _price(_now.lines, again: true) : Future.value());

  Future<void> _price(List<TillLine> lines, {bool again = false}) async {
    _set(_now.copyWith(lines: lines, problem: () => null, sold: () => null, draft: () => null));
    _finalAttempt = null;
    if (lines.isEmpty) {
      _set(_now.withVoucher(0));
      _draftAttempt = null;
      _letGo();
      return;
    }
    final handsOut = passes();
    if (customer.value?.mayHoldPass == false && lines.any((l) => handsOut.contains(l.itemId))) {
      return _set(_now.copyWith(problem: () => const TillPassHolderLeft()));
    }
    // selling offline: the device prices the basket from what it holds, until the connection is back -- #4939 only a basket it
    // can carry as it is
    if (_offlineMode.status.value.active) {
      final blocked = _offlineBlock(lines);
      if (blocked != null) {
        _set(_now.copyWith(draft: () => null, problem: () => blocked));
        return;
      }
      _offlineMode.priceLocally(lines);
      return;
    }
    try {
      final draft = await _draft(lines, receiptId: _last?.receiptId, revision: _last?.revision, reuse: again ? _draftAttempt : null);
      final ids = tillLineIdsFor(_draftAttempt!.requestId, lines.length);
      if (!tillDraftDescribes(draft, lines, lineIds: ids, currency: currency)) throw const TillDraftMismatch();
      _set(_now.copyWith(draft: () => draft));
    } on Object catch (e, st) {
      TraceLogger.instance.error('money', 'till pricing refused', error: e, stackTrace: st);
      // no answer at all: the till goes on selling for cash, when the business has that on and the till has its session
      if (_offlineMode.connectionLost(e)) {
        final blocked = _offlineBlock(lines);
        if (blocked != null) {
          _set(_now.copyWith(draft: () => null, problem: () => blocked));
          return;
        }
        if (await _offlineMode.enter()) {
          _offlineMode.priceLocally(lines);
          return;
        }
      }
      _set(_now.copyWith(draft: () => null, problem: () => e));
    }
  }

  /// #4939 -- why [lines] cannot be sold offline as they are, or null: one check for going offline, pricing and paying.
  TillNeedsConnection? _offlineBlock(List<TillLine> lines) {
    final at = tillOfflineBlockedLine(lines, passes: passes());
    if (at != null) return TillNeedsConnection(lines[at].name);
    if (note.value.isNotEmpty || customer.value != null || _now.voucherMinor > 0) return const TillNeedsConnection();
    return null;
  }

  Future<TillDraft> _draft(List<TillLine> lines, {String? receiptId, int? revision, TillAttempt? reuse}) async {
    Future<TillDraft> call(String? rid, int? rev, {TillAttempt? same}) {
      final header = TillDraftHeader(tillId: tillId, note: note.value, customerId: customer.value?.id);
      final key = '${tillLinesKey(lines)}|${rid ?? ''}|${rev ?? ''}|${tillId ?? ''}|${note.value}|${header.customerId ?? ''}';
      final attempt = TillAttempt.again(same, key, _requestIds);
      _draftAttempt = attempt;
      return port.draft(workspaceId, requestId: attempt.requestId, lines: lines, receiptId: rid, expectedRevision: rev, header: header).timeout(callTimeout);
    }

    try {
      final draft = await call(receiptId, revision, same: reuse);
      _last = draft;
      return draft;
    } on Object catch (e, st) {
      // The receipt moved or is no longer open: price the basket once more as a receipt of its own. The receipt is let
      // go first, so a retry after a lost answer finds the same call and its request id.
      if (receiptId != null && const {KnownRefusal.counterChanged, KnownRefusal.counterNotOpen}.contains(knownRefusalOf(e))) {
        TraceLogger.instance.warn('money', 'till receipt moved, priced again', error: e, stackTrace: st);
        _last = null;
        final draft = await call(null, null, same: reuse);
        _last = draft;
        return draft;
      }
      rethrow;
    }
  }

  /// Meal vouchers worth [minor] are handed over, beside the ones already there: they pay their part of the basket, and the rest
  /// is paid in cash or by card. Vouchers that pay all of it make the sale. More than is left to pay is never taken, as nothing
  /// is given back on a voucher.
  Future<void> payVoucher(int minor) => _serial(() async {
    final draft = _now.draft;
    final left = _now.toPayMinor;
    if (draft == null || left == null || !_open || _offlineMode.status.value.active || minor <= 0 || minor > left) return;
    final taken = _now.voucherPaysMinor + minor;
    _set(_now.copyWith(problem: () => null).withVoucher(taken));
    if (taken < draft.totals.grossMinor) return;
    _givenMinor = taken;
    await _finalize(draft, _voucher);
  });

  /// The vouchers are handed back: the whole basket is paid another way.
  Future<void> removeVoucher() => _serial(() {
    if (!_open || _now.voucherMinor == 0) return Future.value();
    _set(_now.copyWith(problem: () => null).withVoucher(0));
    return _now.draft == null ? _price(_now.lines) : Future.value();
  });

  /// The vouchers of the sale as its tender; empty for none.
  List<TillTender> get _voucher => [if (_now.voucherPaysMinor > 0) TillTender(kind: TenderKind.mealVoucher.wire, amountMinor: _now.voucherPaysMinor)];

  /// Takes [givenMinor] in cash for the whole basket, or for what its vouchers leave: the server records that as the tender, the
  /// till says the change. Less than it is refused here, before anything is sent. The same sale again (a retry after a lost
  /// answer) goes under the request id it already had.
  Future<void> payCash(int givenMinor) => _serial(() async {
    final draft = _now.draft;
    if (draft == null || _now.sold != null) return;
    if (_offlineMode.status.value.active) {
      final blocked = _offlineBlock(_now.lines);
      if (blocked != null) return _set(_now.copyWith(problem: () => blocked));
      return _offlineMode.payLocally(givenMinor);
    }
    // A sale that may have been made is confirmed as it was sent, whatever the cash typed now.
    if (_now.unconfirmed) return _finalize(draft);
    final total = _now.toPayMinor!;
    if (givenMinor < total) {
      _set(_now.copyWith(problem: () => const TillCashShort()));
      return;
    }
    _givenMinor = givenMinor + _now.voucherPaysMinor;
    await _finalize(draft, [..._voucher, TillTender(kind: 'cash', amountMinor: total, cashGivenMinor: givenMinor)]);
  });

  /// #4185 -- asks the terminal for what is left to pay by card ([TillCardFlow.ask]).
  Future<void> payCard() => _serial(_card.ask);

  /// #4185 -- the terminal's answer to the card asked ([TillCardFlow.answer]).
  Future<void> cardAnswer(String outcome, {String providerRef = ''}) => _serial(() => _card.answer(outcome, providerRef: providerRef));

  /// Sends the sale again, under the request id it has: what a sale whose answer was lost, or whose card paid, does. The server answers with
  /// the sale it made, or makes it once.
  Future<void> confirmSale() => _serial(() async {
    final draft = _now.draft;
    if (draft == null || _now.sold != null || !(_now.unconfirmed || _now.cardPaid)) return;
    await _finalize(draft);
  });

  /// Makes the sale with [tenders]; none given is the sale already sent, confirmed as it was.
  Future<void> _finalize(TillDraft draft, [List<TillTender>? tenders]) async {
    final total = draft.totals.grossMinor;
    final sent = tenders ?? _tenders ?? [TillTender(kind: 'cash', amountMinor: total)];
    _tenders = sent;
    _set(_now.copyWith(problem: () => null));
    final key = '${draft.receiptId}|${draft.revision}|${[for (final t in sent) t.tenderId ?? '${t.kind}:${t.amountMinor}'].join(',')}';
    final attempt = TillAttempt.again(_finalAttempt, key, _requestIds);
    _finalAttempt = attempt;
    try {
      final sold = await port
          .finalize(
            workspaceId,
            requestId: attempt.requestId,
            receiptId: draft.receiptId,
            expectedRevision: draft.revision,
            tenders: sent,
          )
          .timeout(callTimeout);
      _finalAttempt = null;
      if (_disposed) {
        TraceLogger.instance.warn('money', 'till sale ${sold.number} made after the till was closed');
        return;
      }
      lastSold = sold.receiptId;
      _set(_now.copyWith(sold: () => sold, change: () => _givenMinor - total).withCard(null).withUnconfirmed(value: false).withSoldCash(value: sent.any((t) => TenderKind.of(t.kind) == TenderKind.cash)));
    } on Object catch (caught, st) {
      TraceLogger.instance.error('money', 'till sale not confirmed', error: caught, stackTrace: st);
      // a sale that waits to be confirmed still does when the server only stopped this attempt
      final e = _sent.answer(attempt.requestId, caught);
      final refusal = knownRefusalOf(e);
      if (!serverAnswered(e) || requestHeldElsewhere(e)) {
        // No answer (a timeout, a lost connection), or #4456 a request id that already holds a request whose answer
        // this call does not get: the sale may have been made.
        _set(_now.copyWith(problem: () => e).withUnconfirmed(value: true));
        return;
      }
      if (sent.any((t) => t.tenderId != null)) {
        // The card's money is taken and the sale refused: it is kept, and tried again under its request id or finished in the receipts.
        _set(_now.copyWith(problem: () => e).withUnconfirmed(value: false));
        return;
      }
      // The server answered: the sale was not made, whatever it said.
      _finalAttempt = null;
      _set(_now.copyWith(problem: () => e).withUnconfirmed(value: false));
      if (refusal == KnownRefusal.counterChanged || refusal == KnownRefusal.counterNotOpen) {
        // This receipt is not the one to sell: the basket is priced again as it is, and says why if that fails too.
        _last = null;
        if (_disposed) return;
        await _price(_now.lines);
        if (_now.problem == null) _set(_now.copyWith(problem: () => e));
      }
    }
  }

  /// #4931 -- the sale priced so far is let go before its tender: the server is told, so its TSE transaction ends
  /// cancelled now rather than at the close of the session.
  void _letGo() {
    final receiptId = _last?.receiptId;
    _last = null;
    final Object cancels = port;
    if (receiptId != null && cancels is TillSaleCancelPort) unawaited(cancels.emptied(workspaceId, receiptId));
  }

  /// The till's own refusal of what was typed, said on the screen: [problem] is the sentence.
  void reject(String problem) => _set(_now.copyWith(problem: () => problem));

  /// The next customer: an empty basket and nothing left of the last sale.
  void next() {
    // a sale the card paid stands in the receipts: the next customer never waits for it
    if (_queued > 0 || (!_now.cardPaid && (_now.unconfirmed || (_now.card != null && !_now.cardUnknown && _now.sold == null)))) return;
    _draftAttempt = null;
    _finalAttempt = null;
    _card.clear();
    _tenders = null;
    // a sale whose card was asked is kept as it is: only one nobody was asked to pay is let go
    if (_now.sold == null && _now.card == null) _letGo();
    _last = null;
    _offlineMode.clearSale();
    if (!_disposed) {
      note.value = '';
      customer.value = null;
    }
    _set(const TillState());
  }

  /// The till is left: a basket nobody is paying is dropped, a sale that may have been made (or is being made) stays
  /// here, to be confirmed when the till is opened again.
  void leave() {
    if (_queued > 0 || _now.unconfirmed) return;
    next();
    chosenTill.value = null;
  }

  void dispose() {
    _disposed = true;
    _offlineMode.dispose();
    chosenTill.dispose();
    note.dispose();
    customer.dispose();
    state.dispose();
  }
}

/// The session as its offline selling and its card payment see it: what the till shows, how an act is run in order, how the
/// basket is priced again and a sale made.
class _Host implements TillOfflineHost, TillCardHost {
  _Host(this._session);

  final TillSession _session;

  @override
  TillState get current => _session._now;

  @override
  void show(TillState next) => _session._set(next);

  @override
  Future<void> serial(Future<void> Function() work) => _session._serial(work);

  @override
  Future<void> priceAgain() => _session._price(_session._now.lines);

  @override
  TillPort get port => _session.port;

  @override
  String get workspaceId => _session.workspaceId;

  @override
  Duration get callTimeout => _session.callTimeout;

  @override
  bool get open => _session._open;

  @override
  String requestId() => _session._requestIds();

  @override
  Future<void> sellBy(TillDraft draft, TillTender tender) {
    _session._givenMinor = draft.totals.grossMinor;
    return _session._finalize(draft, [..._session._voucher, tender]);
  }
}
