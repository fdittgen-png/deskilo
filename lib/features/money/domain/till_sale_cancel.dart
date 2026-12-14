// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4931 -- a till whose sale is let go before its tender: the basket emptied, the server told so, so the sale's TSE
// transaction (Germany) ends cancelled with that reason rather than at the close of the session. A port that keeps no
// such transaction does not implement it.

/// The port of a till that tells the server a sale's basket was emptied.
abstract interface class TillSaleCancelPort {
  /// The basket of the draft [receiptId] was emptied: the sale ends before its tender. Never throws: a call that fails
  /// leaves the server to close the sale out at the end of the session.
  Future<void> emptied(String workspaceId, String receiptId);
}
