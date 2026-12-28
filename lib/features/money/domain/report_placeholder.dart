// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the data fields a report band can reference, read once from the
// name a saved template stores. The order is the registry's (pinned by test:
// the names are part of saved templates); each field knows the topic it is
// grouped under and the value it takes when a document does not supply it.

/// The groups a field belongs to — a reading aid over one flat list.
/// #966 — by TOPIC, in the order an owner reads a document: what the
/// document is, who it is for, who issues it, the amounts, then the
/// specialised reports and the loops.
enum ReportFieldGroup {
  document,
  member,
  seller,
  money,
  bank,
  legal,
  usage,
  vat,
  sites,
  status,
  loops,
  texts,
}

/// #875 — what an absent field is seeded with: Liquid resolves an unknown
/// name to nil, and '' would make a flag truthy.
enum ReportPlaceholderFill { text, flag, list }

/// A data field of the report bands, under the name a template stores.
enum ReportPlaceholder {
  number('number', ReportFieldGroup.document),
  member('member', ReportFieldGroup.member),
  workspace('workspace', ReportFieldGroup.member),
  workspaceAddress('workspace_address', ReportFieldGroup.member),
  period('period', ReportFieldGroup.document),
  issued('issued', ReportFieldGroup.document),
  // #910 — the settlement date the law wants stated.
  dueDate('due_date', ReportFieldGroup.document),
  // #922 — the public-sector references, when the buyer is one.
  purchaseOrder('purchase_order', ReportFieldGroup.document),
  buyerReference('buyer_reference', ReportFieldGroup.document),
  issuedBy('issued_by', ReportFieldGroup.document),
  replaces('replaces', ReportFieldGroup.document),
  total('total', ReportFieldGroup.money),
  // #3851 — the ISO 4217 code.
  currency('currency', ReportFieldGroup.money),
  charges('charges', ReportFieldGroup.money),
  payments('payments', ReportFieldGroup.money),
  voided('voided', ReportFieldGroup.document, fill: ReportPlaceholderFill.flag),
  proforma('proforma', ReportFieldGroup.document, fill: ReportPlaceholderFill.flag),
  copy('copy', ReportFieldGroup.document, fill: ReportPlaceholderFill.flag),
  hasVat('has_vat', ReportFieldGroup.money, fill: ReportPlaceholderFill.flag),
  // `lines` iterates `{label, amount, negative}`; each line also carries
  // `kind`, `pct` and `month` (#1002).
  lines('lines', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  // `vat` iterates `{rate, net, amount}`.
  vat('vat', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  // #480 — the legal mention variables.
  netTotal('net_total', ReportFieldGroup.money),
  vatTotal('vat_total', ReportFieldGroup.money),
  creditNote('credit_note', ReportFieldGroup.document, fill: ReportPlaceholderFill.flag),
  refundTotal('refund_total', ReportFieldGroup.money),
  iban('iban', ReportFieldGroup.bank),
  bic('bic', ReportFieldGroup.bank),
  bankName('bank_name', ReportFieldGroup.bank),
  bankAccount('bank_account', ReportFieldGroup.bank),
  bankCode('bank_code', ReportFieldGroup.bank),
  accountHolder('account_holder', ReportFieldGroup.bank),
  paymentReference('payment_reference', ReportFieldGroup.bank),
  sellerLegalForm('seller_legal_form', ReportFieldGroup.seller),
  sellerRegistration('seller_registration', ReportFieldGroup.seller),
  sellerVatId('seller_vat_id', ReportFieldGroup.seller),
  sellerLegalId('seller_legal_id', ReportFieldGroup.seller),
  exemptionReason('exemption_reason', ReportFieldGroup.seller),
  // #896 — when the tax falls due, in the seller's words.
  vatExigibilityMention('vat_exigibility_mention', ReportFieldGroup.seller),
  // #886 — the client as the postal standard prints them.
  clientName('client_name', ReportFieldGroup.member),
  clientCompany('client_company', ReportFieldGroup.member),
  clientPhone('client_phone', ReportFieldGroup.member),
  clientEmail('client_email', ReportFieldGroup.member),
  clientAddress('client_address', ReportFieldGroup.member),
  clientVatId('client_vat_id', ReportFieldGroup.member),
  clientLegalId('client_legal_id', ReportFieldGroup.member),
  clientMemberNumber('client_member_number', ReportFieldGroup.member),
  // #873 — the consumption report's figures and its records loop.
  usagePaid('usage_paid', ReportFieldGroup.usage),
  usageIncludedHalfDays('usage_included_half_days', ReportFieldGroup.usage),
  usageUsedHalfDays('usage_used_half_days', ReportFieldGroup.usage),
  usageRemainingHalfDays('usage_remaining_half_days', ReportFieldGroup.usage),
  usageExtraHalfDays('usage_extra_half_days', ReportFieldGroup.usage),
  usageOverage('usage_overage', ReportFieldGroup.usage),
  usageSupplements('usage_supplements', ReportFieldGroup.usage),
  usageRecords('usage_records', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  // #878 — the VAT report.
  vatPeriod('vat_period', ReportFieldGroup.vat),
  vatPeriodNet('vat_period_net', ReportFieldGroup.vat),
  vatPeriodVat('vat_period_vat', ReportFieldGroup.vat),
  vatPeriodGross('vat_period_gross', ReportFieldGroup.vat),
  // #896 — which period this is: paid in it, or issued in it.
  vatBasisNote('vat_basis_note', ReportFieldGroup.vat),
  // #946 — the document site and the other sites the month stood at.
  siteName('site_name', ReportFieldGroup.sites),
  siteAddress('site_address', ReportFieldGroup.sites),
  usageSites('usage_sites', ReportFieldGroup.sites),
  // #955 — pending payments and pending expenses apart.
  pendingPaymentsTotal('pending_payments_total', ReportFieldGroup.money),
  pendingExpensesTotal('pending_expenses_total', ReportFieldGroup.money),
  // #934 — the workspace status.
  statusFrom('status_from', ReportFieldGroup.status),
  statusTo('status_to', ReportFieldGroup.status),
  statusInvoiced('status_invoiced', ReportFieldGroup.status),
  statusCreditNotes('status_credit_notes', ReportFieldGroup.status),
  statusPayments('status_payments', ReportFieldGroup.status),
  statusReimbursed('status_reimbursed', ReportFieldGroup.status),
  statusRepartitioned('status_repartitioned', ReportFieldGroup.status),
  statusCredits('status_credits', ReportFieldGroup.status),
  statusNet('status_net', ReportFieldGroup.status),
  statusMembers('status_members', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  declarationStatus('declaration_status', ReportFieldGroup.vat),
  declarationNote('declaration_note', ReportFieldGroup.vat),
  declarationInvoiceCount('declaration_invoice_count', ReportFieldGroup.vat),
  vatFormBoxes('vat_form_boxes', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  configurationRows('configuration_rows', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  vatPositions('vat_positions', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  vatRateTotals('vat_rate_totals', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  paymentTerms('payment_terms', ReportFieldGroup.legal),
  // #881 — 'workspace' | 'member': whether the conditions are the member's own.
  paymentTermsSource('payment_terms_source', ReportFieldGroup.legal),
  latePenalty('late_penalty', ReportFieldGroup.legal),
  recoveryIndemnity('recovery_indemnity', ReportFieldGroup.legal),
  escompte('escompte', ReportFieldGroup.legal),
  insurance('insurance', ReportFieldGroup.legal),
  specialMentions('special_mentions', ReportFieldGroup.legal),
  // #1002 — the period's month name and year, so a designed label can read
  // « Septembre 100 % » without the engine deciding the wording.
  periodMonth('period_month', ReportFieldGroup.document),
  periodYear('period_year', ReportFieldGroup.document),
  // #2376 — the book reports.
  bookPeriod('book_period', ReportFieldGroup.money),
  bookRows('book_rows', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  bookTotalDebit('book_total_debit', ReportFieldGroup.money),
  bookTotalCredit('book_total_credit', ReportFieldGroup.money),
  // #4481 — the till's receipt and day report.
  receiptTitle('receipt_title', ReportFieldGroup.document, till: true),
  receiptTaxLabel('receipt_tax_label', ReportFieldGroup.money, till: true),
  receiptTax('receipt_tax', ReportFieldGroup.money, till: true),
  receiptTotalLabel('receipt_total_label', ReportFieldGroup.money, till: true),
  receiptTenders('receipt_tenders', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list, till: true),
  receiptChangeLabel('receipt_change_label', ReportFieldGroup.money, till: true),
  receiptChange('receipt_change', ReportFieldGroup.money, till: true),
  receiptCopy('receipt_copy', ReportFieldGroup.document, till: true),
  receiptFooter('receipt_footer', ReportFieldGroup.document, till: true),
  // #4583 — the customer's note a sale was made with.
  receiptNote('receipt_note', ReportFieldGroup.document, till: true),
  // #4583 — the customer the sale was made to, with its word.
  receiptCustomer('receipt_customer', ReportFieldGroup.document, till: true),
  // #4873 — who made the sale, with its word.
  receiptSeller('receipt_seller', ReportFieldGroup.document, till: true),
  // #4373 — the tax by VAT rate under the tax, each a label and its amount; empty when one rate holds the whole tax.
  receiptTaxSplit('receipt_tax_split', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list, till: true),
  // #4892 — what an invoice still owes once something was paid or credited:
  // '' while the total is the balance due.
  paidSoFar('paid_so_far', ReportFieldGroup.money),
  credited('credited', ReportFieldGroup.money),
  remainingToPay('remaining_to_pay', ReportFieldGroup.money),
  // #5209 — the invoice's own payment reference, frozen at issue.
  invoiceReference('invoice_reference', ReportFieldGroup.bank),
  // The dated tax rules the document froze at issue, each a `line`. No shipped
  // design reads it: naming them on paper is the business's own choice.
  taxRules('tax_rules', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  // What a month's bill lists, each row a `label` and an `amount` with its sign, and how its balance stands.
  entitlement('entitlement', ReportFieldGroup.usage),
  services('services', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  servicesTotal('services_total', ReportFieldGroup.money),
  packages('packages', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  openPositions('open_positions', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  paymentsCredits('payments_credits', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  invoicedSeparately('invoiced_separately', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  balanceState('balance_state', ReportFieldGroup.money),
  balanceAmount('balance_amount', ReportFieldGroup.money),
  balanceNote('balance_note', ReportFieldGroup.money),
  // yes on an invoice that asks for a deposit, for a design of the business's own
  depositInvoice('deposit_invoice', ReportFieldGroup.document, fill: ReportPlaceholderFill.flag),
  // yes on an invoice that takes a deposit invoice off
  finalInvoice('final_invoice', ReportFieldGroup.document, fill: ReportPlaceholderFill.flag),
  // the delivery term of a quote, an order and their invoice: the code and the place as entered, such as DAP Lyon
  deliveryTerm('delivery_term', ReportFieldGroup.document),
  // a member's own prices in three groups, each row a `label`, an `amount` and, for a price paid on use, a `when`
  documentTitle('document_title', ReportFieldGroup.document),
  termsFrom('terms_from', ReportFieldGroup.document),
  priceBasis('price_basis', ReportFieldGroup.money),
  termsDiscount('terms_discount', ReportFieldGroup.money),
  nextTerms('next_terms', ReportFieldGroup.document),
  monthlyPrices('monthly_prices', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  usePrices('use_prices', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list),
  includedItems('included_items', ReportFieldGroup.loops, fill: ReportPlaceholderFill.list);

  const ReportPlaceholder(this.key, this.group, {this.fill = ReportPlaceholderFill.text, this.till = false});

  /// The name a template stores and a band references.
  final String key;

  /// The topic the field picker shows it under.
  final ReportFieldGroup group;

  /// What an absent field is seeded with.
  final ReportPlaceholderFill fill;

  /// A field of the till's receipt and day report (#4481).
  final bool till;

  static final Map<String, ReportPlaceholder> _byKey = {for (final p in values) p.key: p};

  /// The field stored as [key], or null for a name the registry does not have
  /// (an owner's `text.<key>`, or a name from another build).
  static ReportPlaceholder? of(String key) => _byKey[key];
}
