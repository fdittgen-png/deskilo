// SPDX-License-Identifier: AGPL-3.0-or-later
import 'feature_when_off_kind.dart';
import 'workspace_feature.dart';

/// What each switch does when it is off, for the money a business asks for: invoices, customers, VAT and the books.
const Map<WorkspaceFeature, WhenOff> whenOffBilling = {
  WorkspaceFeature.oneTimeCustomers: Refuses(
    ['save_customer_order_draft_v1'],
    'the name and address typed on an order for someone met once',
  ),
  WorkspaceFeature.projectSchedule: Refuses(
    ['project_schedule_v1'],
    'the chart of the tasks of a project',
  ),
  WorkspaceFeature.projectMilestones: Refuses(
    ['project_milestone_v1'],
    'the milestones of a project; what they put on an invoice stays',
  ),
  WorkspaceFeature.projectTime: Refuses(
    ['project_member_time'],
    'the time members record themselves; whoever may invoice records time as before',
  ),
  WorkspaceFeature.deliveryCharges: Refuses(
    ['save_charge_code_v1'],
    'freight and packing that come onto a quote or an order by themselves',
  ),
  WorkspaceFeature.customerItemCodes: Refuses(
    ['customer_item_code_resolve_v1', 'customer_item_codes_v1', 'save_customer_item_code_v1'],
    'the numbers a customer uses for your articles; a confirmed order keeps those it was given',
  ),
  WorkspaceFeature.interWorkspaceOrders: Refuses(
    ['propose_counterpart_v1', 'accept_counterpart_v1', 'add_counterpart_item_v1'],
    'an order proposed to a linked business and accepted there; what waits is still sent back',
  ),
  WorkspaceFeature.invoicingWizard: ShownNoMore('the guided close of the month and its reminder among the tasks'),
  WorkspaceFeature.expenseRepartition: Refuses(
    ['distribute_expense', 'set_repartition_rule'],
    'the page that shares an expense out over the members',
  ),
  WorkspaceFeature.settlementFold: ShownNoMore('the fold of the invoices under the one that regroups them'),
  WorkspaceFeature.financeFaces: ShownNoMore('the four faces of my finances; they read as one column'),
  WorkspaceFeature.paymentReminders: ShownNoMore(
    'the daily reminders that go out by themselves; a person still sends one by hand',
    ownSentence: true,
  ),
  WorkspaceFeature.expenseCategories: Refuses(
    ['expense_category_retire_v1', 'expense_category_save_v1'],
    'the page of the categories an expense is filed under; the built-in ones are offered',
  ),
  WorkspaceFeature.usageRecords: ShownNoMore('the record of each counted booking and the page that lists them'),
  WorkspaceFeature.numberSequences: KeepsApplying(
    'the stored prefixes, digits and restarts go on numbering each document, but a credit note takes the series of the '
    'invoices; the page that edits them goes',
    functions: ['set_number_sequence'],
  ),
  WorkspaceFeature.workspaceStatus: Refuses(
    ['kpi_customer_quality', 'kpi_sales_quality'],
    'the page of what was invoiced, collected and shared out, and the cash book',
  ),
  WorkspaceFeature.expenseRepartitionWizard: ShownNoMore(
    'the guided steps that share a cost out; the one-step form stays',
  ),
  WorkspaceFeature.vatGroups: KeepsApplying(
    'the fiscal group stored on a rate goes on deciding where a sale is posted; only the choice of it goes',
  ),
  WorkspaceFeature.vatRateHistory: KeepsApplying(
    'a new value of a rate that was stored with its date applies from that date; only the editor of the versions '
    'goes',
  ),
  WorkspaceFeature.vatCounterparty: KeepsApplying(
    'the VAT treatment stored for a member goes on applying to their invoices; only the tile that sets it goes',
    functions: ['set_member_vat_treatment'],
  ),
  WorkspaceFeature.memberPaymentTerms: KeepsApplying(
    'the payment terms stored for a member go on deciding when their invoice is due; only the pages that show and '
    'change them go',
    functions: ['request_payment_terms_change'],
  ),
  WorkspaceFeature.paymentTermProfiles: Refuses(
    [
      'payment_term_profile_retire_v1', 'payment_term_profile_save_v1', 'request_payment_term_profile_change',
      'set_document_payment_terms_v1',
    ],
    'the page of the payment terms and their choice on an invoice or a bill',
  ),
  WorkspaceFeature.usageReport: ShownNoMore('the letter that tells a member what they used and what is left'),
  WorkspaceFeature.vatReport: ShownNoMore('the report of every taxable position, as a letter and as a file'),
  WorkspaceFeature.priceNegotiations: Refuses(
    ['propose_price_negotiation'],
    "a member's own prices; the tariff applies again",
  ),
  WorkspaceFeature.moneyTab: Refuses(
    ['replace_fee_bands', 'site_rental_book_v1', 'space_rental_book_series_v1', 'space_rental_book_v2'],
    'every page of money, for the business and for its members',
  ),
  WorkspaceFeature.accessorySupplements: ShownNoMore(
    'the price of an accessory on a seat, in the plan and on the monthly bill',
  ),
  WorkspaceFeature.onlinePayments: Refuses(
    ['open_payment_intent', 'open_standalone_payment_intent_v1', 'set_payment_credentials'],
    'the button that pays a bill online and the page of the payment provider',
  ),
  WorkspaceFeature.invoicing: Refuses(
    ['business_receivables_page_v1', 'business_receivables_summary_v1', 'create_invoice', 'kpi_open_receivables'],
    'the invoices with their archive, and every page that builds on them',
  ),
  WorkspaceFeature.adminInvoicing: ShownNoMore(
    'the right of an administrator to issue invoices; the owner keeps it',
    ownSentence: true,
  ),
  WorkspaceFeature.dunning: Refuses(
    ['set_dunning_rules'],
    'the levels of a late invoice, their letters and the mark that a reminder is due',
  ),
  WorkspaceFeature.memberReports: ShownNoMore('the financial agreement and the monthly report of payments'),
  WorkspaceFeature.vatManagement: KeepsApplying(
    'the stored VAT rates go on applying to every invoice; only the pages of the rates and returns go',
    functions: ['set_vat_rates'],
  ),
  WorkspaceFeature.vatDeclarations: Refuses(
    ['open_hmrc_connection_v1', 'save_vat_declaration'],
    'the pages of the VAT returns and their attention lines',
  ),
  WorkspaceFeature.einvoiceCustomerDelivery: Refuses(
    [
      'einvoice_delivery_file_into_inbox_v1', 'einvoice_delivery_unreadable_v1', 'einvoice_upload_store_v1',
      'ingest_einvoice', 'set_einvoice_credentials',
    ],
    "the sending of an invoice straight to the customer's own service, and the inbox of received ones",
  ),
  WorkspaceFeature.subscriptionInvoices: Refuses(
    ['create_invoice'],
    'the invoice of the membership fee before its month',
  ),
  WorkspaceFeature.usageInvoices: Refuses(
    ['create_invoice'],
    'the invoice of what a month cost beyond the subscription',
  ),
  WorkspaceFeature.invoiceSettlement: Refuses(
    ['settle_invoices'],
    'the page that regroups open invoices into one',
  ),
  WorkspaceFeature.invoiceJourney: ShownNoMore('the steps on an invoice that say whose move it is'),
  WorkspaceFeature.billingCustomers: Refuses(
    [
      'billing_customer_create_once', 'billing_customer_create_v1', 'save_customer_address_v1',
      'save_customer_group_v1', 'set_customer_group_v1',
      'site_rental_book_v1', 'space_rental_book_series_v1', 'space_rental_book_v2',
    ],
    'the pages of the customers with their groups, orders and engagements',
  ),
  WorkspaceFeature.customerQuotes: Refuses(
    [
      'amend_customer_quote_v1', 'cancel_customer_quote_v1', 'convert_customer_quote_v1',
      'discard_customer_quote_draft_v1', 'issue_quote_deposit_v1', 'prepare_quote_conversion_v1',
      'prepare_quote_deposit_v1', 'record_customer_quote_decision_v1',
      'save_customer_quote_draft_v1', 'send_customer_quote_v1', 'set_aside_customer_quote_v1',
    ],
    'the quotes with their pages, search and menu entry, and asking for a deposit; a deposit asked before stays on its '
    'order and is deducted from the invoice of that order',
  ),
  WorkspaceFeature.serviceFulfilment: Refuses(
    ['link_service_fulfilment_invoice_v1', 'open_service_fulfilment_v1', 'transition_service_fulfilment_v1'],
    'the pages that follow an ordered service from its start to its end',
  ),
  WorkspaceFeature.salesOrders: Refuses(
    [
      'amend_customer_order_v1', 'cancel_customer_order_v1', 'close_customer_order_rest_v1',
      'confirm_customer_order_v1', 'create_order_from_quote_v1', 'customer_contact_erase_v1',
      'customer_contact_retire_v1', 'customer_contact_save_v1', 'discard_customer_order_draft_v1',
      'invoice_customer_order_v1', 'prepare_order_invoice_v1', 'save_customer_order_draft_v1',
      'set_customer_payment_method_v1', 'set_delivery_tracking_v1', 'set_order_ship_dates_v1',
    ],
    'the orders of the customers with their pages, search and menu entry',
  ),
  WorkspaceFeature.useCatalogue: ShownNoMore('the one page of every membership, pass and single use on sale'),
  WorkspaceFeature.carnets: Refuses(
    ['sell_credit'],
    'the sale of a carnet of half-days and the page of the carnets',
  ),
  WorkspaceFeature.accountingBook: Refuses(
    [
      'delete_book_account', 'place_retention_hold', 'release_retention_hold', 'save_book_account', 'save_book_mapping',
      'save_book_profile',
    ],
    'the chart of accounts, the exports and who keeps the books',
  ),
  WorkspaceFeature.supplyClassification: KeepsApplying(
    'the kind of supply stored on a service goes on deciding where it is taxed; only the choice of it goes',
  ),
  WorkspaceFeature.viesVerification: Refuses(
    ['vies_check_subject'],
    "the check of a customer's VAT number against the EU's register",
  ),
  WorkspaceFeature.recapitulativeStatement: ShownNoMore(
    'the list of the services sold to businesses in other EU countries, as a file',
  ),
  WorkspaceFeature.inputVat: Refuses(
    ['submit_expense'],
    'the VAT rate and the deductible share on an expense',
  ),
  WorkspaceFeature.salesTax: Refuses(
    ['create_invoice', 'set_tax_exemption_certificate'],
    "the invoices of a business in a country with a sales tax, and a member's exemption certificates",
  ),
  WorkspaceFeature.accountingPeriods: Refuses(
    ['close_book_period_v1', 'reopen_book_period_v1'],
    'the page that closes a period of the books and logs the exports',
  ),
  WorkspaceFeature.accountingConnectors: Refuses(
    [
      'delete_accounting_map_v1', 'open_accounting_connection_v1', 'record_file_deliveries_v1',
      'save_accounting_map_v1', 'set_accounting_credentials', 'set_accounting_token_v1',
    ],
    'the connections to an accounting system and the pages that map the accounts',
  ),
  WorkspaceFeature.bankImport: Refuses(
    [
      'allocate_bank_line_v1', 'archive_bank_account_v1', 'attach_bank_line_payment_v1', 'book_bank_line_v1',
      'import_bank_statement_v1', 'import_bank_statement_v2', 'link_bank_line_payout_v1',
      'match_bank_line_recorded_v1', 'match_bank_line_supplier_credit_v1', 'match_bank_line_till_cards_v1', 'match_bank_line_till_deposit_v1',
      'match_bank_line_v1',
      'move_payment_credit_v1', 'pair_bank_lines_v1',
      'pay_bill_from_bank_line_v1', 'pay_credited_bill_from_bank_line_v1', 'reconcile_bank_line_out_v1', 'reconcile_bank_line_refund_part_v1',
      'reopen_bank_line_v1', 'return_bank_line_out_v1', 'reverse_bank_line_bill_payment_v1', 'review_bank_line_v1',
      'save_bank_account_v1', 'set_aside_bank_line_v1', 'take_bank_line_payment_v1', 'unallocate_bank_line_v1',
      'unbook_bank_line_v1', 'unmatch_bank_line_in_v1', 'unmatch_bank_line_recorded_v1',
      'unmatch_bank_line_supplier_credit_v1',
      'unmatch_bank_line_till_cards_v1', 'unmatch_bank_line_till_deposit_v1', 'unreconcile_bank_line_out_v1', 'unreconcile_bank_line_refund_v1',
    ],
    'the pages of the bank with its accounts, statements and suggested matches',
  ),
  WorkspaceFeature.mtdSubmission: Refuses(
    ['file_vat_declaration_hmrc_v1', 'open_hmrc_connection_v1'],
    'the sending of a UK return to HMRC; the file for bridging stays',
  ),
  WorkspaceFeature.guestPasses: Refuses(
    ['revoke_guest_pass', 'save_guest_pass_offer', 'sell_guest_pass'],
    'the sale of a pass to a guest and its page',
  ),
  WorkspaceFeature.reminderEmail: Refuses(
    ['begin_reminder_email_v1'],
    'the choice to send a payment reminder by e-mail',
  ),
  WorkspaceFeature.invoiceEmail: Refuses(
    ['begin_invoice_email_v1'],
    'the action that sends an issued invoice by e-mail',
  ),
  WorkspaceFeature.standaloneInvoicing: Refuses(
    [
      'convert_customer_quote_v1', 'invoice_customer_order_v1', 'issue_quote_deposit_v1',
      'issue_standalone_invoice_v1', 'prepare_order_invoice_v1', 'prepare_quote_conversion_v1',
      'prepare_quote_deposit_v1', 'preview_standalone_invoice_v1', 'project_work_v1',
      'save_standalone_invoice_draft_v1', 'session_room_hire_invoice_v1',
    ],
    'the invoice without a month, with the quotes, projects and tills that build on it, and asking for a deposit; a '
    'deposit asked before stays an open invoice that is paid like any other, and the rest is invoiced once this is on',
  ),
  WorkspaceFeature.accountingExportProfiles: Refuses(
    ['accounting_export_profile_retire_v1', 'accounting_export_profile_save_v1'],
    "the page of the settings an accountant's file needs",
  ),
  WorkspaceFeature.vatFilingProfiles: Refuses(
    ['vat_filing_profile_retire_v1', 'vat_filing_profile_save_v1'],
    'the page of who files the VAT returns, country by country',
  ),
  WorkspaceFeature.invoiceCreditNotes: Refuses(
    ['issue_invoice_credit_note_v1', 'preview_invoice_credit_note_v1'],
    'the credit note on an issued invoice without a month',
  ),
  WorkspaceFeature.businessesOnOtherServers: KeepsApplying(
    'Links that exist stay and can be ended; no new ones are made. An order under way can be answered or taken back; none is sent.',
  ),
};
