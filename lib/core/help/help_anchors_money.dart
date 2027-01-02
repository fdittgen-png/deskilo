// SPDX-License-Identifier: AGPL-3.0-or-later

/// #4746 — the anchors of the money module: sales, purchases, billing customers, VAT, the master data of money and
/// the till, kept apart from [HelpAnchor] so neither file outgrows its length budget. They join [HelpAnchor.all]
/// through help_anchor_index.dart like every other.
abstract final class MoneyHelpAnchor {
  /// #4496 -- Master data › Bank accounts.
  static const moneyBankAccounts = 'user.money.bank.accounts';

  /// #5136 -- the movements of a statement and what each can become.
  static const moneyBankLines = 'user.money.bank.lines';

  /// The card sales of the till, and the movement of the bank that pays them.
  static const moneyBankCards = 'user.money.bank.cards';

  /// A payout of a payment service for payments recorded by hand.
  static const moneyBankPayouts = 'user.money.bank.payouts';

  /// The owner's own money, put in or taken out by a movement of the bank.
  static const moneyBankOwn = 'user.money.bank.own';

  /// #4512 — the categories an expense is filed under; #4522 — the payment-term profiles; #4529 — the service categories: all kept on the Master data page.
  static const moneyExpenseCategories = 'user.money.expense.categories';
  static const moneyPaymentTermProfiles = 'user.money.payment.term.profiles';
  static const moneyServiceCategories = 'user.money.service.categories';

  /// The part of the service categories about one that is an activity: its kind, words, rooms, people and booking rules.
  static const moneyServiceCategoryActivity = 'user.money.service.categories.activity';
  static const moneyAccountingExportProfiles =
      'user.money.accounting.export.profiles';
  static const moneyVatFilingProfiles = 'user.money.vat.filing.profiles';

  /// #4518 — the contacts of a supplier, their roles and the terms agreed with it.
  static const moneySupplierContacts = 'user.money.supplier.contacts';
  static const moneySupplierBalance = 'user.money.suppliers.balance';
  static const moneyUseCatalogue = 'user.money.use.catalogue'; // #4718

  /// #4164 — the billing customers: whom the business invoices, with or without an account.
  static const moneyBillingCustomers = 'user.money.customers.billing';

  /// #4164 B2 — a billing customer's access to their own invoices: the
  /// seller's invitation and the account's code.
  static const moneyBillingAccess = 'user.money.customers.access';

  /// #4168 — a billing customer linked to the business it is: the id a
  /// business gives a supplier, the supplier's request, and the answer.
  static const moneyBillingLink = 'user.money.customers.link';

  /// A supplier or a customer whose business is on another server: what the connection is, who may make it, what is seen.
  static const moneyOtherServer = 'user.money.customers.other-server';

  /// The invitation to a business on another server: how it is made, sent and taken back.
  static const moneyOtherServerInvite = 'user.money.customers.other-server.invite';

  /// An invitation from another server, opened: the business behind it, and the own supplier or customer it is.
  static const moneyOtherServerOpen = 'user.money.customers.other-server.open';

  /// What a person compares, and over which contact, before agreeing to a connection or to new keys.
  static const moneyOtherServerAgree = 'user.money.customers.other-server.agree';

  /// An invoice of a linked business: where it waits, how it is taken over, and what its new account means.
  static const moneyPurchasesLinked = 'user.money.purchases.linked';
  static const moneyBilledToYou = 'user.money.finances.billed';

  /// #4165 — a customer invoice without a month: issued by the business, paid by the customer apart from monthly invoices.
  static const moneyStandaloneInvoice = 'user.money.invoices.standalone';
  static const moneyStandalonePayment = 'user.money.finances.standalone';

  /// #4558 — the credit note of an issued invoice without a month, and how it differs from marking it erroneous.
  static const moneyInvoiceCreditNote = 'user.money.invoices.credit-note';

  /// Where the goods of a cancelled invoice are, and what to do with those the customer keeps.
  static const moneyInvoiceGoodsCancelled = 'user.money.invoices.goods-cancelled';

  /// Paying a credit note back: whole, in parts, or kept as credit for the next invoice.
  static const moneyPayBack = 'user.money.invoices.pay-back';

  /// #4166 — the customer quotes: an offer to a billing customer, sent and amended as revisions.
  static const moneyQuotes = 'user.money.quotes';

  /// The deposit asked on an accepted quote: its own invoice, what the quote says of it, and the rest.
  static const moneyQuoteDeposit = 'user.money.quotes.deposit';
  static const moneyOrders = 'user.money.orders'; // #4623 — the sales orders: taken, confirmed, amended, never an invoice

  /// The freight, packing and handling of quotes and orders: their list, and how they come onto a document.
  static const moneyDeliveryCharges = 'user.money.delivery-charges';

  /// Goods for a customer in another country: when the sale is without VAT, and the VAT numbers and the sender it asks for.
  static const moneyGoodsAbroad = 'user.money.goods-abroad';

  /// The papers that prove goods without VAT really left, and the list of the invoices that lack one.
  static const moneyGoodsProofs = 'user.money.goods-proofs';

  /// The codes customers give the articles: where they are kept, what finds them and which papers name them.
  static const moneyCustomerCodes = 'user.money.customer-codes';

  /// The card of a quote or an order that goes to a linked business, and what linked businesses sent.
  static const moneyOrdersLinked = 'user.money.orders.linked';
  static const moneyOrdersReceived = 'user.money.orders.received';

  /// What a linked supplier says of its shipments, on the purchase order.
  static const moneyOrdersShipment = 'user.money.orders.shipment';

  /// An order two linked businesses both have: a change or a cancellation that waits, the form a buyer asks for a change
  /// with, the two documents that differ, and the switch that takes over by itself.
  static const moneyOrdersChanges = 'user.money.orders.changes';
  static const moneyOrdersWish = 'user.money.orders.wish';
  static const moneyOrdersDiffer = 'user.money.orders.differ';
  static const moneyOrdersAutomatic = 'user.money.orders.automatic';

  /// The switch at the link with a supplier: it is told when its invoice is refused, and whether it was opened.
  static const moneyPurchasesRefusal = 'user.money.purchases.refusal';

  /// #4510 — a line of a quote or an invoice picked from the service catalogue.
  static const moneyLineService = 'user.money.lines.service';
  static const moneyEngagements = 'user.money.engagements';

  /// The page that brings customers, suppliers, items and opening stock from a file, and the page of one file.
  static const moneyFromFile = 'user.money.from-file';
  static const moneyStock = 'user.money.stock';
  static const moneyStockPlaces = 'user.money.stock.places';
  static const moneyStockReorder = 'user.money.stock.reorder';
  static const moneyStockValue = 'user.money.stock.value';
  static const moneyStockRegistry = 'user.money.stock.registry';
  static const moneyStockItem = 'user.money.stock.item';

  /// The card with the components of an item, and how many can still be made.
  static const moneyStockComposition = 'user.money.stock.composition';

  /// The one form for a new item and for the change of one: what is sold and bought, the price, the codes.
  static const moneyStockItemForm = 'user.money.stock.item-form';

  /// Many sizes and colours of one item at once: the values to choose, the lines to fill, what saving switches off.
  static const moneyStockSizes = 'user.money.stock.sizes';

  /// #4483 — acting on an item from the list: the phone's chips, the desk's toolbar.
  static const moneyStockActions = 'user.money.stock.actions';
  static const moneyStockGroups = 'user.money.stock.groups';

  /// #4523 -- shelf labels and price tags: the formats and Print labels.
  static const moneyStockLabels = 'user.money.stock.labels';
  static const moneyStockReversals = 'user.money.stock.reversals';
  static const moneyStockCycleCounts = 'user.money.stock.cycle';
  static const moneyStockScanning = 'user.money.stock.scanning';
  static const moneyStockNfc = 'user.money.stock.nfc';
  static const moneyStockRfid = 'user.money.stock.rfid';
  static const moneyStockWhereIs = 'user.money.stock.whereis';
  static const moneyStockExpiry = 'user.money.stock.expiry';
  static const moneyStockUnits = 'user.money.stock.units';
  static const moneyStockBulkRead = 'user.money.stock.bulkread';
  static const moneyTill = 'user.money.till';
  static const moneyTillBasket = 'user.money.till.basket'; // #4366
  static const moneyTillKeys = 'user.money.till.keys';
  static const moneyTillWeighed = 'user.money.till.weighed';
  static const moneyTillPay = 'user.money.till.pay';

  /// A sale paid with a meal voucher, in whole or in part, and its money back.
  static const moneyTillVoucher = 'user.money.till.voucher';
  static const moneyGoodsDelivery = 'user.money.goods-delivery'; // #4561 goods delivered apart from the invoice
  static const moneyTillDrawer = 'user.money.till-drawer';
  static const moneyTillDrawerOpen =
      'user.money.till-drawer.open'; // #4367 the float
  static const moneyTillDrawerCount = 'user.money.till-drawer.count';
  static const moneyTillDrawerDifference = 'user.money.till-drawer.difference';
  static const moneyTillDrawerDayClose = 'user.money.till-drawer.day-close';
  static const moneyTillDrawerTse =
      'user.money.till-drawer.tse'; // #4369 the German TSE
  static const moneyTillDrawerDsfinvk =
      'user.money.till-drawer.dsfinvk'; // #4370 the DSFinV-K export and the registration sheet
  static const moneyTillJournal =
      'user.money.till-journal'; // #4371 the French till journal
  static const moneyTillLayout = 'user.money.till-layout';
  static const moneyTillLayoutCanvas = 'user.money.till-layout.canvas';
  static const moneyTillLayoutCatalogue = 'user.money.till-layout.catalogue';
  static const moneyTillLayoutPreview = 'user.money.till-layout.preview';
  static const moneyTillCategories = 'user.money.till-categories'; // #4530
  static const moneyTillOffline = 'user.money.till-offline';
  static const moneyTillPrinter = 'user.money.till-printer';
  static const moneyTillReceipts = 'user.money.till.receipts';

  /// What a payment provider reported about an online payment, and the form that says what it was.
  static const moneyPaymentsReported = 'user.money.payments.reported';
  static const moneyPaymentsSayWhat = 'user.money.payments.say-what';

  /// #3527 — the Sales, Purchases and Cash pages.
  static const moneySales = 'user.money.sales';
  static const moneyPurchases = 'user.money.purchases';
  static const moneyPurchasesDelivery = 'user.money.purchases.delivery';
  /// What the business pays its suppliers regularly: the page, and the form of a new one.
  static const moneyPurchasesRecurring = 'user.money.purchases.recurring';

  /// Which places a lease covers: what a floor takes in, why one is refused, how one leaves.
  static const moneyPurchasesLeasePlaces = 'user.money.purchases.lease.places';

  /// How the places of a lease are used in a week, and what still stands on them after their last day.
  static const moneyPurchasesLeaseUse = 'user.money.purchases.lease.use';
  static const moneyCash = 'user.money.cash';

  /// Whether a period adds up, asked on the accounting page and before the hand-over to the accountant.
  static const moneyPeriodCheck = 'user.money.accounting.period-check';

  /// How the fee each payment provider keeps is taxed: the step of the books, and the choice for one provider.
  static const moneyProviderFees = 'user.money.accounting.provider-fees';

  /// #3470 — the business's accounting journals, every export's codes.
  static const moneyAccountingJournals = 'user.money.accounting-journals';

  /// #3527 — an expense's VAT: rate, deductible share, fixed asset and a
  /// purchase from a supplier abroad.
  static const moneyExpenseVat = 'user.money.expenses.vat';

  // ── money · VAT ────────────────────────────────────────────────────
  /// The rate table: names, percentages, groups, the default star.
  static const moneyVatRates = 'user.money.vat.rates';

  /// The fiscal group a rate carries and what falls in each.
  static const moneyVatGroups = 'user.money.vat.groups';

  /// The periodic declaration built from the period's invoices.
  static const moneyVatDeclaration = 'user.money.vat.declaration';

  /// Out of scope, exempt or charging — what the norm then demands.
  static const moneyVatRegime = 'user.money.vat.regime';

  /// The intra-community number, checked for its country's shape.
  static const moneyVatNumber = 'user.money.vat.number';

  /// The account collected VAT is posted to.
  static const moneyVatAccount = 'user.money.vat.account';

  /// The statutory sentence a seller who charges no VAT prints.
  static const moneyVatExemptionReason = 'user.money.vat.exemption-reason';

  /// What counts towards the limit for small businesses, and which limit holds.
  static const moneyVatSmallBusinessLimit = 'user.money.vat.small-business-limit';

  /// Which flat-rate regime an Italian business without VAT is under.
  static const moneyVatFlatRate = 'user.money.vat.flat-rate';

  /// The work list of a project: its filters, what the totals cover, the file, the sheet and the way to an invoice.
  static const invoicingProjectReport = 'user.invoicing.project-report';
}
