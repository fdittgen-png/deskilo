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

/// The rentals to invoice, which say what could not be read in a sentence of their own.
const _rentalParts = {'rentals'};

/// What goes on with businesses on other servers, of suppliers, customers and orders: one sentence for all.
const _otherServerParts = {'otherServers', 'otherServerCustomers', 'otherServerOrders'};

/// The sentence of a row saying that [part] could not be read.
String attentionUnreadTitle(AppLocalizations l10n, String part) =>
    _rentalParts.contains(part)
        ? l10n.attentionRentalsUnread
        : part == 'goodsProofs'
        ? l10n.attentionGoodsProofsUnread
        : _otherServerParts.contains(part)
        ? l10n.attentionOtherServersUnread
        : _moneyParts.contains(part)
        ? l10n.attentionUnreadMoney(part)
        : _workParts.contains(part)
        ? l10n.attentionUnreadWork(part)
        : _yourParts.contains(part)
        ? l10n.attentionUnreadYours(part)
        : _stoppedParts.contains(part)
        ? l10n.attentionUnreadStopped(part)
        : l10n.attentionUnread(part);
