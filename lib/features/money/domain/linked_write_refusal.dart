// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a message to a linked business was not taken. The server names two of the cases by the same code, so its own
// sentence decides between them.
import '../../../core/codes/dk_code.dart';
import '../../../core/failure/app_failure.dart';
import 'billing_party_link.dart';
import 'supplier_party_link.dart' show billingCustomersManagePermission;

/// The right to use messages, by its wire name.
const messagesPermission = 'useMessages';

/// Whoever holds one of these reads the links of the customers, as billing_customers_readable answers on the server.
const customerLinkReaders = {billingCustomersManagePermission, 'issueInvoices', 'viewFinances'};

/// Why nothing was sent.
enum LinkedWriteRefusal {
  /// The link is no longer confirmed, or the person may no longer read it.
  ended,

  /// Whoever agreed to the link is no longer a member of the other business.
  personLeft,

  /// One of the two blocked the other, or the person lets nobody write: which of the two is never said.
  unreachable,

  /// Too many messages in a short time.
  limit;

  /// The kind of [refusal]; null for one this app does not know.
  static LinkedWriteRefusal? of(Refusal refusal) => switch (refusal) {
    Refusal(cause: BillingPartyLinkRefusal(kind: BillingPartyLinkRefusalKind.unknown)) => ended,
    Refusal(code: DkCode.dku04, :final message) =>
      (message ?? '').startsWith('nobody of the linked business') ? personLeft : ended,
    Refusal(message: 'recipient unavailable') => unreachable,
    Refusal(message: 'message limit reached') => limit,
    _ => null,
  };
}
