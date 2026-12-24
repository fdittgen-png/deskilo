// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2495 — what the money feature caches, by table. Composed in
// lib/app/realtime_invalidations.dart.
import '../../../core/realtime/invalidation_map.dart' show kResyncSignal;
import '../../../core/realtime/invalidation_registry.dart';
import 'money_providers.dart';
import 'month_bills_provider.dart';
import 'purchase_approval_provider.dart';
import 'purchase_providers.dart';
import 'use_catalogue_providers.dart';
import 'vat_declaration_providers.dart';

final moneyInvalidations = [
  // Membership/feature changes and the existing resume resync clear both
  // the count and any open decision detail. No purchase-table feed is assumed.
  InvalidationContribution(const ['members', 'workspaces'], [
    purchaseApprovalPageProvider,
    purchaseApprovalDetailProvider,
    // somebody who joins, leaves or gets a right changes who decides
    purchaseDecisionProvider,
  ]),
  // the VAT of a bill, stated afterwards: the document and its lines, and what the VAT return and the check of a period show
  InvalidationContribution(const ['purchase_documents'], [
    purchasesProvider,
    purchaseDetailProvider,
    purchaseDecisionProvider,
    vatLeftOutProvider,
    vatDeclarationsProvider,
    vatReturnBoxesProvider,
  ]),
  InvalidationContribution(
    const ['ledger_entries', 'payment_intents', 'quota_extensions'],
    [
      myStatementProvider,
      myLedgerProvider,
      // #512 — every money change can move the cross-month position.
      myAccountProvider,
    ],
  ),
  // #4843 -- a decided request for extra half-days (an event) and every money change move the month's allowance and
  // what a member holds: the member's statement and holdings refetch beside one's own.
  // A decided or withdrawn price deal changes the member's prices.
  InvalidationContribution(const ['events'], [myStatementProvider, priceNegotiationProvider]),
  InvalidationContribution(
    const ['events', 'ledger_entries', 'quota_extensions'],
    [memberStatementProvider, heldUsesProvider],
  ),
  InvalidationContribution(const ['invoices'], [invoicesProvider]),
  // A member's bill for the month is asked again when it is no longer what is left to invoice (the overview compares),
  // not at each change of an invoice; after changes that may have been missed, always.
  InvalidationContribution(const [kResyncSignal], [monthBillsProvider]),
  // What a bill is made of: only the sign is renewed, and the open invoicing page asks for the month again.
  InvalidationContribution(const ['ledger_entries', 'reservations'], [billedChangeProvider]),
  InvalidationContribution(
    const ['services'],
    [servicesProvider, allServicesProvider],
  ),
  InvalidationContribution(const ['fee_bands'], [feeBandsProvider]),
  InvalidationContribution(
    const ['packages'],
    [packagesProvider, allPackagesProvider],
  ),
  // A workspaces-row change reaches the money settings derived from it.
  InvalidationContribution(
    const ['workspaces'],
    [invoicePdfTemplateProvider, dunningRulesProvider],
  ),
];
