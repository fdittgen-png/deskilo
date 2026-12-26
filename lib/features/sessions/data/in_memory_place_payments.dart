// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the classes in memory cost and what the people hold, for the Demo and the tests, with the server's rules: the pass
// is tried first and goes down by one, a place without one stays open, and an open place is settled once, by a pass or by
// an invoice. The invoice is a number only: the Demo's books are not touched from here.
import '../domain/roster_payment.dart';

/// What people hold, where a store beside the rosters keeps it: a place paid by a pass is a use of that pass there.
abstract interface class HeldPasses {
  /// How many classes [memberId] can still take from what they hold now; with [sessionId] only from what covers that class.
  int classesLeftOf(String memberId, {String? sessionId});

  /// Takes a class in [sessionId] from what [memberId] holds; null when nothing they hold pays for one.
  PlacePaidBy? takeClass(String memberId, {String? sessionId});

  /// The place of [memberId] was cancelled: the last class taken comes back to what paid for it.
  void returnClass(String memberId);
}

/// The prices of the classes and the passes of the people, beside the rosters in memory.
class InMemoryPlacePayments {
  /// [prices] by session, in minor units of [currency] (a class without one is free); [passes] the classes left by member.
  /// With [held] the passes are the ones that store keeps, and [passes] is not read.
  InMemoryPlacePayments({
    required this.currency,
    required Map<String, int> prices,
    Map<String, int> passes = const {},
    this.held,
  }) : _prices = {...prices},
      _passes = {...passes};

  final String currency;
  final HeldPasses? held;
  final Map<String, int> _prices;
  final Map<String, int> _passes;
  int _invoices = 0;

  /// What a place of [memberId] in [sessionId] made at the desk or the door owes: paid by a pass held, else open.
  PlacePayment placeOf(String sessionId, String memberId) {
    final price = priceOf(sessionId);
    if (price == 0) return PlacePayment(currency: currency);
    final paid = _take(memberId, sessionId);
    return PlacePayment(currency: currency, openMinor: paid == null ? price : null, paidBy: paid);
  }

  /// One class from what [memberId] holds, or null when nothing is left.
  PlacePaidBy? _take(String memberId, [String? sessionId]) {
    if (held case final store?) return store.takeClass(memberId, sessionId: sessionId);
    final left = _passes[memberId] ?? 0;
    if (left == 0) return null;
    _passes[memberId] = left - 1;
    return PlacePaidBy(PlacePaidKind.pass, left: left - 1);
  }

  /// [memberId] holds a pass of [classes] from now on, as one sold or granted at the desk.
  void sold(String memberId, int classes) => _passes[memberId] = (_passes[memberId] ?? 0) + classes;

  /// The place [payment] of [memberId] was cancelled: the class its pass gave comes back.
  void cancelled(String memberId, PlacePayment? payment) {
    if (payment?.paidBy?.kind != PlacePaidKind.pass) return;
    if (held case final store?) return store.returnClass(memberId);
    sold(memberId, 1);
  }

  /// What a place in [sessionId] costs; 0 for a free class.
  int priceOf(String sessionId) => _prices[sessionId] ?? 0;

  /// How many classes [memberId] has left on what they hold; with [sessionId] on what covers that class.
  int leftOf(String? memberId, {String? sessionId}) => switch (held) {
    final store? => memberId == null ? 0 : store.classesLeftOf(memberId, sessionId: sessionId),
    null => _passes[memberId] ?? 0,
  };

  /// Whether [memberId] holds a class that would pay a place, in [sessionId] where the class is given.
  bool holds(String memberId, {String? sessionId}) => leftOf(memberId, sessionId: sessionId) > 0;

  /// What pays an open place of [memberId], in [sessionId], by [how]; null when they hold nothing to take.
  PlacePaidBy? pay(String memberId, SettleHow how, {String? sessionId}) => switch (how) {
    SettleHow.pass => _take(memberId, sessionId),
    SettleHow.invoice => PlacePaidBy(PlacePaidKind.invoice, number: 'INV-${++_invoices}'),
  };
}
