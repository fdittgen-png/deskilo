// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- holdings kept in memory: the Demo's and the tests'. [of] answers what a member holds in a
// business; nothing is ever written here (a person only reads what they hold).
import '../domain/session_holdings.dart';

class InMemorySessionHoldings implements SessionHoldingsPort {
  InMemorySessionHoldings(this._of);

  final SessionHoldings Function(String workspaceId, String memberId) _of;

  @override
  Future<SessionHoldings> holdingsOf(String workspaceId, String memberId) async => _of(workspaceId, memberId);
}
