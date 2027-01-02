// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The monthly subscriptions of a business in memory, for the Demo and the tests, under the server's rules: a membership with
// a price is opened at its sale with its first month invoiced, and the business ends one at the revision it was read at,
// once for each request.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/session_holdings.dart';
import '../domain/session_products.dart';

/// Keeps the subscriptions sold and what became of those a member started with.
class InMemorySessionSubscriptions {
  final _sold = <String, List<HeldSubscription>>{};

  /// The subscriptions ended, as they stand since, by id.
  final _ended = <String, HeldSubscription>{};

  /// The requests answered.
  final _answered = <String>{};

  /// The id of the subscription opened by the sale [requestId].
  static String idOf(String requestId) => 'demo-subscription-$requestId';

  /// The subscriptions of [memberId], who holds [held]: the [started] ones they had before, and those sold since. One
  /// whose month sold was taken back is over with its sale.
  List<HeldSubscription> of(String memberId, List<HeldEntitlement> held, {List<HeldSubscription> started = const []}) {
    final undone = {
      for (final e in held)
        if (e.state == HeldState.revoked) e.id.replaceFirst('demo-given-', 'demo-subscription-'),
    };
    return [
      for (final s in [...started, ...?_sold[memberId]])
        _ended[s.id] ?? (undone.contains(s.id) ? s.endedAfter(s.startDate) : s),
    ];
  }

  /// Opens the subscription the sale [requestId] of [product] to [memberId] makes, from [start], its first month invoiced.
  void open(String requestId, String memberId, SessionProduct product, DateTime start) =>
      (_sold[memberId] ??= []).add(
        HeldSubscription(
          id: idOf(requestId),
          name: product.name,
          priceMinor: product.priceMinor,
          currency: product.currency,
          startDate: start,
          state: HeldSubscriptionState.active,
          quotaPeriod: product.quotaPeriod,
          quota: product.quota,
          billed: {billingMonth(start)},
        ),
      );

  /// Ends [held] (null: no such subscription) from [from] on, as the request [requestId] asks it on [today]; refused as the
  /// server refuses it.
  void end(String requestId, HeldSubscription? held, {required int revision, required DateTime from, required DateTime today}) {
    if (_answered.contains(requestId)) return;
    if (from.isBefore(today)) throw _refused(DkCode.dko07, 'in_the_past');
    if (held == null) throw _refused(DkCode.dko07, 'subscription_unknown');
    if (held.revision != revision) throw _refused(DkCode.dko11, 'revision');
    if (held.state == HeldSubscriptionState.cancelled) throw _refused(DkCode.dko07, 'not_now');
    final last = DateTime(from.year, from.month, from.day - 1);
    _ended[held.id] = held.endedAfter(last.isBefore(held.startDate) ? held.startDate : last);
    _answered.add(requestId);
  }

  /// Ends [held], its holder's own, as the request [requestId] asks it on [today], and answers its last day.
  DateTime? leave(String requestId, HeldSubscription? held, DateTime today) {
    if (held == null) throw _refused(DkCode.dkn01, 'not_yours');
    if (_answered.contains(requestId)) return held.endDate;
    final last = held.lastDayIfEndedOn(today);
    if (last == null) throw _refused(DkCode.dko07, 'not_now');
    _answered.add(requestId);
    return (_ended[held.id] = held.endedAfter(last)).endDate;
  }

  /// The server's refusal [code] for [reason].
  static PostgrestException _refused(String code, String reason) =>
      PostgrestException(message: 'a subscription is not changed', code: code, details: '{"reason": "$reason"}');
}

/// A person's own end of a subscription in memory: [mine] is what they have subscribed to in a business, kept in [_store].
class InMemoryOwnSubscriptions implements OwnSubscriptionsPort {
  InMemoryOwnSubscriptions(this._store, {required this.mine, required this.today});

  final InMemorySessionSubscriptions _store;
  final Future<List<HeldSubscription>> Function(String workspaceId) mine;
  final DateTime Function() today;

  @override
  Future<DateTime?> end(String workspaceId, {required String requestId, required String subscriptionId}) async {
    final held = (await mine(workspaceId)).where((s) => s.id == subscriptionId).firstOrNull;
    return _store.leave(requestId, held, today());
  }
}
