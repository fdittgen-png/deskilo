// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the standard letter, apart from its layouts. Pure Dart: the app fills them from its translations, the
// command line prints the English ones.

/// The words a default layout needs, in the reader's language.
class LetterStrings {
  const LetterStrings({
    this.invoice = 'Invoice',
    this.proforma = 'Proforma',
    this.statement = 'Statement',
    this.everyMonth = 'Every month',
    this.onlyWhenUsed = 'Only when used',
    this.included = 'Included',
    this.payments = 'Payments report',
    this.usage = 'Consumption report',
    this.status = 'Workspace status',
    this.sites = 'Also at',
    this.reminder = 'Reminder',
    this.issuedOn = 'Issued on',
    this.dueOn = 'Due on',
    this.orderRef = 'Order',
    this.serviceRef = 'Service',
    this.description = 'Description',
    this.qty = 'Qty',
    this.unitPrice = 'Unit price',
    this.total = 'Total',
    this.paymentsLabel = 'Payments',
    this.balance = 'Balance due',
    this.regards = 'Kind regards',
    this.page = 'Page',
    this.records = 'What was consumed',
    this.creditNote = 'Credit note',
    this.depositInvoice = 'Deposit invoice',
    this.finalInvoice = 'Final invoice',
    this.deliveryTerm = 'Delivery term:',
    this.replaces = 'Replaces',
    this.net = 'Net',
    this.vat = 'VAT',
    this.vatNumber = 'VAT number',
    this.purchaseOrder = 'Purchase order',
    this.expectedOn = 'Expected delivery',
    this.quote = 'Quote',
    this.validUntil = 'Valid until',
    this.order = 'Order confirmation',
    this.orderedOn = 'Ordered on',
    this.wantedBy = 'Wanted by',
    this.shipsOn = 'Ships on',
    this.listPrice = 'List price',
    this.orderDiscount = 'Order discount',
    this.fromQuote = 'Quote',
    this.yourArticle = 'Your article:',
    this.deliveryNote = 'Delivery note',
    this.deliveredOn = 'Delivered on',
    this.deliveredFor = 'For',
    this.left = 'Left to deliver',
    this.invoiceTotal = 'Invoice total',
    this.paidSoFar = 'Paid so far',
    this.credited = 'Credited',
    this.remaining = 'Remaining to pay',
    this.statusNet = 'Net',
    this.paymentReference = 'Payment reference',
    this.memberNumber = 'Member number',
    this.unitNet = 'Unit price excl. VAT',
    this.lineNet = 'Total excl. VAT',
    this.totalGross = 'Total incl. VAT',
    this.supplied = 'Supplied: {{ period }}',
    this.correctsOf = 'Credit note on invoice {{ corrected_number }} of {{ corrected_issued }}',
    this.corrects = 'Credit note on invoice {{ corrected_number }}',
    this.newDeadline = 'Please pay by {{ new_deadline }} at the latest.',
  });

  /// The headings of the prices of a line before tax, and the name of the total with its VAT.
  final String unitNet, lineNet, totalGross;

  /// Whole sentences that carry their placeholders: the period supplied, the invoice a credit note corrects with and
  /// without its day, and the new deadline of a reminder.
  final String supplied, correctsOf, corrects, newDeadline;

  /// The headings of the three groups of a member's prices.
  final String everyMonth, onlyWhenUsed, included;

  final String invoice, proforma, statement, payments, usage, status,
      sites,
      reminder, issuedOn, dueOn, orderRef, serviceRef, description, qty, unitPrice, total,
      paymentsLabel,
      balance, regards, page, records, creditNote, depositInvoice, finalInvoice, replaces, net, vat, vatNumber,
      purchaseOrder, expectedOn, quote, validUntil, deliveryNote, deliveredOn, deliveredFor, left,
      // #4623 — the order confirmation
      order, orderedOn, wantedBy, shipsOn, listPrice, orderDiscount, fromQuote,
      // the label of the customer's own code, under a line of an order or a delivery note
      yourArticle,
      // #4892 — what an invoice still owes once something was paid or credited
      invoiceTotal, paidSoFar, credited, remaining,
      // the status report's net figure, never a balance due
      statusNet,
      // #5209 — the label of the invoice's own payment reference
      paymentReference,
      // the label of the customer's own member number
      memberNumber,
      // the label of the delivery term of a quote, an order and their invoice
      deliveryTerm;
}

/// [s] as the text of a layout element, its mark-up characters escaped. Placeholders in it stay placeholders.
String letterText(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
