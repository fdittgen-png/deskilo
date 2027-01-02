// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2495 — what the money feature caches, by table. Composed in
// lib/app/realtime_invalidations.dart.
import '../../../core/realtime/invalidation_map.dart' show kResyncSignal;
import '../../../core/realtime/invalidation_registry.dart';
import 'bank_statement_providers.dart';
import 'billing_customer_providers.dart';
import 'book_profile_providers.dart' show bookChartProvider;
import 'books_page_providers.dart' show bookYearCheckProvider;
import 'charge_bill_providers.dart';
import 'counter_book_providers.dart' show counterBookProvider;
import 'counter_hanging_providers.dart' show counterHangingProvider;
import 'counterpart_providers.dart';
import 'customer_item_code_providers.dart';
import 'customer_order_providers.dart';
import 'customer_quote_providers.dart';
import 'customer_vat_number_providers.dart';
import 'einvoice_inbox_providers.dart';
import 'expense_schedule_providers.dart';
import 'former_member_providers.dart';
import 'goods_abroad_providers.dart' show goodsAbroadFactsProvider, goodsFormReadsProvider;
import 'goods_proof_providers.dart';
import 'goods_with_customer_providers.dart';
import 'money_providers.dart';
import 'month_bills_provider.dart';
import 'order_payments_left_out_providers.dart';
import 'payment_reversals_provider.dart';
import 'payments_left_open_provider.dart';
import 'period_check_providers.dart' show periodCheckChangeProvider;
import 'pickable_units_provider.dart';
import 'premises_lease_providers.dart';
import 'provider_fee_providers.dart';
import 'purchase_approval_provider.dart';
import 'purchase_order_providers.dart';
import 'purchase_providers.dart';
import 'recorded_payments_providers.dart' show receivedPaymentsProvider, recordedPaymentsPageProvider;
import 'sales_contribution_providers.dart';
import 'small_business_providers.dart' show smallBusinessStandingProvider;
import 'standalone_invoice_providers.dart' show invoiceServicesProvider;
import 'supplier_balance_provider.dart';
import 'supplier_item_terms_provider.dart';
import 'supplier_providers.dart';
import 'till_bills_providers.dart' show tillBillsWaitingProvider;
import 'till_providers.dart' show tillStockProvider;
import 'till_sales_left_out_providers.dart';
import 'unassigned_money_provider.dart';
import 'use_catalogue_providers.dart';
import 'vat_declaration_providers.dart';
import 'vies_providers.dart';

final moneyInvalidations = [
  // An account set for an entry kind: the chart shows it.
  InvalidationContribution(const ['book_mappings'], [bookChartProvider]),
  // Worked out from other lists, and so read again when one of them is. Read again in the same moment they keep what they
  // show until the new answer is there (#5851); after it, a page would show a gap, and an open form lose a field.
  InvalidationContribution(const ['book_mappings', 'invoices'], [bookYearCheckProvider]),
  InvalidationContribution(const ['billing_party_links'], [linkedCustomersProvider]),
  InvalidationContribution(const ['purchase_documents'], [waitingLinkedInvoicesProvider]),
  InvalidationContribution(const ['billing_customers', 'members', 'customer_vat_numbers'], [goodsFormReadsProvider]),
  // Membership/feature changes and the existing resume resync clear both
  // the count and any open decision detail. No purchase-table feed is assumed.
  InvalidationContribution(const ['members', 'workspaces'], [
    purchaseApprovalPageProvider,
    purchaseApprovalDetailProvider,
    // somebody who joins, leaves or gets a right changes who decides
    purchaseDecisionProvider,
  ]),
  // somebody whose leaving was decided can be, or is, a customer
  InvalidationContribution(const ['members'], [formerMemberFactsProvider]),
  // an invoice of the inbox says which purchase it is in
  InvalidationContribution(const ['purchase_documents'], [eInvoiceInboxProvider]),
  // the VAT of a bill, stated afterwards: what the VAT return and the check of a period show
  InvalidationContribution(const ['purchase_documents'], [
    vatLeftOutProvider,
    vatDeclarationsProvider,
    vatReturnBoxesProvider,
  ]),
  // a payment on an order gets its document, or money comes in, moves or goes back: what stands beside the return
  InvalidationContribution(
    const ['customer_orders', 'customer_quote_deposits', 'invoices', 'invoice_matches', 'ledger_entries'],
    [orderPaymentsLeftOutProvider],
  ),
  // sales of the till declared before are taken into the next return
  InvalidationContribution(const ['vat_declarations'], [
    vatDeclarationsProvider,
    vatReturnBoxesProvider,
    tillSalesLeftOutProvider,
    tillInReturnsProvider,
  ]),
  // a deposit invoice made from a payment is a document of the return
  InvalidationContribution(const ['customer_quote_deposits'], [vatDeclarationsProvider, vatReturnBoxesProvider]),
  InvalidationContribution(
    const ['ledger_entries', 'payment_intents', 'quota_extensions'],
    [
      myStatementProvider,
      myLedgerProvider,
      // #512 — every money change can move the cross-month position.
      myAccountProvider,
    ],
  ),
  // The server writes the row of a payment again for each refund, dispute and
  // fee of it and for each answer, so its table stands for all of them. After a
  // lost connection they are read again too: one may have been missed.
  InvalidationContribution(
    const ['payment_intents', kResyncSignal],
    [paymentReversalsProvider, paymentReportsProvider, paymentReportProvider, myPaymentIntentsProvider],
  ),
  // #4843 -- a decided request for extra half-days (an event) and every money change move the month's allowance and
  // what a member holds: the member's statement and holdings refetch beside one's own.
  // A decided or withdrawn price deal changes the member's prices.
  InvalidationContribution(const ['events'], [myStatementProvider, priceNegotiationProvider]),
  InvalidationContribution(
    const ['events', 'ledger_entries', 'quota_extensions'],
    [memberStatementProvider, heldUsesProvider],
  ),
  InvalidationContribution(const ['invoices'], [invoicesProvider, invoiceByIdProvider]),
  // the sum received in a month and the list behind it: a payment books an entry, settles an invoice and writes the match
  InvalidationContribution(
    const ['ledger_entries', 'invoices', 'invoice_matches'],
    [receivedPaymentsProvider, recordedPaymentsPageProvider],
  ),
  // an invoice a payment left open: gone once it is matched, cancelled or carried by another one
  InvalidationContribution(
    const ['ledger_entries', 'payment_intents', 'invoice_matches', 'invoices'],
    [paymentsLeftOpenProvider],
  ),
  // a payment no invoice has taken keeps its customer's reminders back and offers the match on their invoices
  InvalidationContribution(const ['ledger_entries'], [unassignedMoneyProvider]),
  // what counts against the limit for small businesses, and that somebody has read what the till changed
  InvalidationContribution(
    // where the law counts money received, a payment moves the turnover: each one, and each refund, writes the match
    const ['invoices', 'invoice_matches', 'small_business_till_told', kResyncSignal],
    [smallBusinessStandingProvider],
  ),
  // A member's bill for the month is asked again when it is no longer what is left to invoice (the overview compares),
  // not at each change of an invoice; after changes that may have been missed, always.
  InvalidationContribution(const [kResyncSignal], [monthBillsProvider]),
  // A bill that goes out, is cancelled or is corrected, and a charge that is booked or moved, change what stands on no bill.
  InvalidationContribution(const ['ledger_entries', 'invoices'], [chargesWithoutBillProvider, chargeMonthProvider]),
  // What a bill is made of: only the sign is renewed, and the open invoicing page asks for the month again.
  InvalidationContribution(const ['ledger_entries', 'reservations'], [billedChangeProvider]),
  InvalidationContribution(
    const ['services'],
    [servicesProvider, allServicesProvider, invoiceServicesProvider],
  ),
  InvalidationContribution(const ['fee_bands'], [feeBandsProvider]),
  InvalidationContribution(
    const ['packages'],
    [packagesProvider, allPackagesProvider],
  ),
  // A workspaces-row change reaches the money settings derived from it.
  InvalidationContribution(
    const ['workspaces'],
    [invoicePdfTemplateProvider, dunningRulesProvider, subscriptionLevelsProvider],
  ),
  // The tables below are not on the change feed: they serve this app's own writes (savedTo).
  InvalidationContribution(const ['vat_rates'], [vatRatesProvider]),
  InvalidationContribution(const ['provider_fee_kinds'], [providerFeesProvider]),
  // What the open business sets at its own links to customers and to suppliers.
  InvalidationContribution(const ['billing_party_links'], [billingPartyLinksProvider]),
  InvalidationContribution(const ['party_links'], [partyLinksProvider]),
  // The connections with businesses on other servers, and the invitations to them.
  InvalidationContribution(const ['remote_business_links', 'remote_link_invitations'], [remoteLinksProvider]),
  // The orders with them. The states on the pages change with a message of the other server, so they are also read again after
  // a change of the document itself.
  InvalidationContribution(
    const ['remote_orders', 'remote_business_links', 'purchase_orders', 'customer_orders'],
    [remoteOrdersProvider, remoteOrdersOfDocumentsProvider, remoteOrderProvider],
  ),
  InvalidationContribution(const ['number_sequences'], [numberSequencesProvider]),
  InvalidationContribution(const ['suppliers'], [suppliersProvider, supplierReviewsProvider, supplierBankHistoryProvider]),
  // A contract of the business shows its price, its state and its periods with the bills matched to them.
  InvalidationContribution(const ['expense_schedules'], [expenseSchedulesProvider, leaseCommitmentsProvider]),
  // The week of a lease lists the bookings on its places; its classes are read again with everything else.
  InvalidationContribution(const ['reservations', kResyncSignal], [leaseUseProvider]),
  // What a supplier asks for an item and the units it is bought in stand in its articles.
  InvalidationContribution(const ['supplier_item_mappings'], [supplierItemTermsProvider, itemOrderUnitsProvider]),
  // A bill changes what is owed, what waits for a decision and what an order has been billed.
  InvalidationContribution(
    const ['purchase_documents'],
    [
      purchasesProvider,
      purchaseDetailProvider,
      payablesProvider,
      purchaseApprovalPageProvider,
      purchaseApprovalDetailProvider,
      purchaseDecisionProvider,
      supplierBalancesProvider,
      toPayProvider,
      purchaseExchangeRateProvider,
      supplierCreditsProvider,
    ],
  ),
  // An expense a member hands in is filed as a bill in the same step in which its event is written, and a decision on it too.
  InvalidationContribution(const ['events'], [purchasesProvider, payablesProvider, toPayProvider]),
  // What a movement has become changes the work list, what an equal movement is offered, and the counts of its statement.
  InvalidationContribution(
    const ['bank_statement_lines'],
    [bankWorkListProvider, bankLastTimeProvider, bankStatementsProvider],
  ),
  // Money a supplier paid back changes what the credit note still has.
  InvalidationContribution(
    const ['purchase_supplier_refunds'],
    [bankWorkListProvider, purchasesProvider, purchaseDetailProvider, supplierBalancesProvider, supplierCreditsProvider, toPayProvider],
  ),
  // An open answer of the month's check names takings the bank has not paid: it is asked for again.
  InvalidationContribution(const ['bank_statement_lines', 'till_card_matches'], [periodCheckChangeProvider]),
  // Cash of a till that arrived at the bank is offered to no other movement.
  InvalidationContribution(const ['till_deposit_matches'], [bankWorkListProvider]),
  InvalidationContribution(const ['till_card_matches'], [bankWorkListProvider]),
  // So is a payment recorded by hand that a payout holds.
  InvalidationContribution(const ['bank_line_recorded_parts'], [bankWorkListProvider]),
  // A bill paid from the drawer is owed less, and no longer waits.
  InvalidationContribution(
    const ['till_bill_payments'],
    [
      tillBillsWaitingProvider,
      purchasesProvider,
      purchaseDetailProvider,
      payablesProvider,
      supplierBalancesProvider,
      toPayProvider,
    ],
  ),
  InvalidationContribution(
    const ['purchase_documents', 'purchase_orders'],
    [orderBillsProvider, billMatchProvider],
  ),
  InvalidationContribution(
    const ['purchase_orders'],
    [purchaseOrdersProvider, purchaseOrderReceiptsProvider, purchaseOrderSendsProvider],
  ),
  InvalidationContribution(const ['customer_quotes'], [customerQuotesProvider, customerQuoteProvider]),
  // what two linked businesses share stands or falls with the document it was made from
  InvalidationContribution(const ['customer_quotes', 'customer_orders', 'purchase_orders'], [counterpartsProvider]),
  // The deposit of a quote is read with the quote and with its order: asked, paid, waiting for approval or credited, both
  // are read again. The two lists show no deposit and stay out: events move with every request in the space.
  InvalidationContribution(
    const ['customer_quote_deposits', 'invoices', 'invoice_matches', 'events'],
    [customerQuoteProvider, customerOrderProvider],
  ),
  // A delivery moves its order: the order, the list and what is left to deliver change together. Goods that come back to be sent
  // again, and the correction of such a return, write a movement only, and open or close the order all the same.
  InvalidationContribution(
    const ['customer_orders', 'goods_deliveries', 'stock_movements'],
    [
      customerOrdersProvider,
      businessOrdersProvider,
      orderBacklogProvider,
      customerOrderProvider,
      customerOrderHistoryProvider,
    ],
  ),
  // What an order needs changes with the orders, with what left on deliveries and with what suppliers were asked for.
  InvalidationContribution(const ['customer_orders', 'goods_deliveries', 'stock_movements', 'purchase_orders'], [orderSupplyProvider]),
  // What a document is estimated to earn changes with it, with the goods that move and with what an article costs.
  InvalidationContribution(
    const ['customer_quotes', 'customer_orders', 'goods_deliveries', 'stock_movements', 'supplier_item_mappings'],
    [salesContributionProvider],
  ),
  InvalidationContribution(const ['goods_deliveries', 'stock_movements'], [goodsDeliveriesProvider, goodsDeliveryFactsProvider]),
  // What a customer keeps of a cancelled invoice, and what of a credit note still lies here, change with the document and
  // with every way its goods take.
  InvalidationContribution(
    const ['invoices', 'goods_deliveries', 'stock_movements'],
    [goodsWithCustomerProvider, goodsOfInvoiceProvider, goodsOfCreditNoteProvider],
  ),
  // a customer made with their first booking or sale is a new member row: their name stands in the rows at once
  InvalidationContribution(
    const ['billing_customers', 'members'],
    [billingCustomersProvider, billingCustomersWithOneTimeProvider, billingCustomersAsSentProvider],
  ),
  // the country a customer or a member lives in says what goods on a document being written still need
  InvalidationContribution(
    const ['billing_customers', 'members'],
    [goodsAbroadFactsProvider, memberViesCheckProvider, customerVatNumbersProvider],
  ),
  // a quote or an order that is still open is sold with a number the customer has now
  InvalidationContribution(
    const ['customer_vat_numbers'],
    [customerVatNumbersProvider, goodsAbroadFactsProvider, customerQuoteProvider, customerOrderProvider],
  ),
  // a paper recorded or withdrawn, and an invoice issued, cancelled or credited, change what is missing
  InvalidationContribution(const ['goods_proof_records', 'invoices'], [invoiceGoodsProofsProvider, goodsProofsMissingProvider]),
  // a customer's code stands on its two cards and on the drafts of its orders
  InvalidationContribution(const ['customer_item_codes'], [customerItemCodesProvider, customerOrderProvider]),
  InvalidationContribution(const ['invoice_matches'], [invoiceMatchesProvider]),
  // the receipts of the counter, those the card paid that have none yet, and what the till may still sell
  InvalidationContribution(const ['counter_receipts'], [counterBookProvider, counterHangingProvider]),
  InvalidationContribution(const ['stock_movements'], [tillStockProvider]),
];
