// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person ends their own monthly subscription, sent with recovery after a lost answer: asked again, it is the same request.
import '../domain/session_holdings.dart';
import 'intent_requests.dart';

/// What came of it: the last day the server set, or why it was not done ([refused], for the page to word).
typedef OwnSubscriptionEnd = ({Object? refused, DateTime? lastDay});

/// Ends a person's own subscriptions through [_port].
class OwnSubscriptionCommands {
  OwnSubscriptionCommands(this._port);

  final OwnSubscriptionsPort _port;
  final _requests = IntentRequests('the end of a subscription');

  /// Ends [subscriptionId] of [workspaceId] with the month that runs.
  Future<OwnSubscriptionEnd> end(String workspaceId, String subscriptionId) async {
    DateTime? lastDay;
    final refused = await _requests.run('$workspaceId|$subscriptionId', (id) async {
      lastDay = await _port.end(workspaceId, requestId: id, subscriptionId: subscriptionId);
    });
    return (refused: refused, lastDay: lastDay);
  }
}
