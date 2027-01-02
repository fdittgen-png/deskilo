// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sentences of What needs you for a part that could not be read, by the id of its source.
import '../../../../l10n/app_localizations.dart';

/// The parts of money's work beyond the invoices, which name what could not
/// be read in a sentence of their own.
const _moneyParts = {
  'openClassPlaces',
  'purchaseApprovals',
  'settlementReviews',
  'eInvoiceInbox',
  'bankLines',
  'vatReturns',
  'accountingConnections',
};

/// The parts of the stock's, the people's and the assistant's work, which
/// name what could not be read in a sentence of their own.
const _workParts = {
  'stockLow',
  'stockCounts',
  'stockCountTasks',
  'stockTransfers',
  'rightsRequests',
  'linkRequests',
  'assistantAccess',
};

/// The parts of the person's own work, which name what could not be read in
/// a sentence of their own.
const _yourParts = {
  'placeOffers',
  'lostBookings',
  'myDocuments',
  'messageRequests',
};

/// What stopped outside DesKilo, which names what could not be read in sentences of its own.
const _stoppedParts = {
  'cardPayments',
  'tillSignatures',
  'invoiceMails',
  'orderMails',
  'classNotices',
  'accountingTransfers',
  'refusedStatuses',
};

/// More of what stopped outside, in a sentence of its own.
const _untoldParts = {'accountingUnclear', 'passNotices', 'roomNotices'};

/// The rentals to invoice, which say what could not be read in a sentence of their own.
const _rentalParts = {'rentals'};

/// What goes on with businesses on other servers, of suppliers, customers and orders: one sentence for all.
const _otherServerParts = {'otherServers', 'otherServerCustomers', 'otherServerOrders'};

/// The sentence of a row saying that [part] could not be read.
String attentionUnreadTitle(AppLocalizations l10n, String part) => switch (part) {
  'goodsProofs' => l10n.attentionGoodsProofsUnread,
  'customerKinds' => l10n.attentionCustomerKindsUnread,
  'paymentsLeftOpen' => l10n.attentionPaymentsLeftOpenUnread,
  _ when _rentalParts.contains(part) => l10n.attentionRentalsUnread,
  _ when _otherServerParts.contains(part) => l10n.attentionOtherServersUnread,
  _ when _moneyParts.contains(part) => l10n.attentionUnreadMoney(part),
  _ when _workParts.contains(part) => l10n.attentionUnreadWork(part),
  _ when _yourParts.contains(part) => l10n.attentionUnreadYours(part),
  _ when _untoldParts.contains(part) => l10n.attentionUnreadUntold(part),
  _ when _stoppedParts.contains(part) => l10n.attentionUnreadStopped(part),
  _ => l10n.attentionUnread(part),
};
