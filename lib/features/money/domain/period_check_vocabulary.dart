// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the check of a period, each decoded once from the name the server sends. Every list has an entry for a
// name this build does not know, so a newer server's word is never read as an older one.

/// How a part of the check, or the whole of it, came out.
enum PeriodCheckState {
  clean('clean'),
  differences('differences'),

  /// Not checked: the part could not be read, or the answer says something this build does not know. It is never clean.
  unknown('unavailable');

  const PeriodCheckState(this.wire);

  final String wire;

  /// The state named [wire]; a name nobody knows is [unknown], which never reads as clean.
  static PeriodCheckState of(String? wire) => values.firstWhere(
    (s) => s.wire == wire,
    orElse: () => PeriodCheckState.unknown,
  );
}

/// The five parts of the check, in the order they are shown. The first, the third and the fourth cover the whole
/// business; the entries and the exports cover one issuer.
enum PeriodCheckPart {
  receivables(wholeBusiness: true),
  postings(wholeBusiness: false),
  provider(wholeBusiness: true),
  checks(wholeBusiness: true),
  exports(wholeBusiness: false);

  const PeriodCheckPart({required this.wholeBusiness});

  final bool wholeBusiness;
}

/// What else than a cash reason sent money of the drawer to money in transit.
enum PeriodCheckWaiting {
  cashDeposit('cash_deposit'),
  supplierBill('supplier_bill'),
  refusedSale('refused_sale'),

  /// A cause this build has no words for.
  unknown('');

  const PeriodCheckWaiting(this.wire);

  final String wire;

  /// The cause named [wire], or [unknown].
  static PeriodCheckWaiting of(String? wire) => values.firstWhere(
    (w) => w.wire == wire && w != unknown,
    orElse: () => unknown,
  );
}

/// Why something is listed: a difference, or something known and correct.
enum PeriodCheckReason {
  doesNotAddUp('does_not_add_up'),
  otherSite('other_site'),
  noPosting('no_posting'),
  blocked('blocked'),
  taxPointOtherMonth('tax_point_other_month'),
  lateVatCorrection('late_vat_correction'),
  capturedNotCredited('captured_not_credited'),
  capturedPaymentUncredited('captured_payment_uncredited'),
  matchCreditAmount('match_credit_amount'),
  matchCrossesWorkspaces('match_crosses_workspaces'),
  extraPaymentUnbacked('extra_payment_unbacked'),
  invoiceCrossesWorkspaces('invoice_crosses_workspaces'),
  ledgerCrossesWorkspaces('ledger_crosses_workspaces'),
  neverExported('never_exported'),
  changedAfterExport('changed_after_export'),

  /// A closed period keeps another amount received than the payments of its days come to.
  closedReceipt('closed_receipt'),

  /// Fees a provider kept in another currency than the books: they are not posted.
  feeOtherCurrency('fee_other_currency'),

  /// Nobody chose yet how the fees of a provider are taxed.
  feeKindMissing('fee_kind_missing'),

  /// Fees for services from abroad on days the business charged no VAT: a question for its accountant.
  feeVatToCheck('fee_vat_to_check'),

  /// Sales at a till on a day nobody closed: the books do not hold them yet.
  tillDayOpen('till_day_open'),

  /// Sales booked on their own day although their session was closed on another one.
  tillDayOtherDate('till_day_other_date'),

  /// Money of the drawer that is left on money in transit at the end of the period.
  tillInTransit('till_in_transit'),

  /// Card takings of the till that the bank has not paid after the days of the setting.
  tillCardsUnpaid('till_cards_unpaid'),

  /// Meal vouchers of the till that the voucher company has not paid after the days of the setting.
  tillVouchersUnpaid('till_vouchers_unpaid'),

  /// A reason this build does not know: what it stands for is not checked.
  unknown('');

  const PeriodCheckReason(this.wire);

  final String wire;

  /// The reason named [wire], or [unknown].
  static PeriodCheckReason of(String? wire) => values.firstWhere(
    (r) => r.wire == wire && r != unknown,
    orElse: () => unknown,
  );
}

/// What moved the amount customers owe.
enum PeriodCheckMove {
  invoiced('invoiced'),
  credited('credited'),
  voided('voided'),
  grouped('grouped'),
  paid('paid'),
  overpaid('overpaid'),
  refunded('refunded'),
  reopened('reopened'),
  writtenOff('written_off'),

  /// Any other movement: one a newer server names, and those of money not used yet, which are not shown one by one.
  unknown('');

  const PeriodCheckMove(this.wire);

  final String wire;

  /// The movement named [wire], or [unknown].
  static PeriodCheckMove of(String wire) => values.firstWhere(
    (m) => m.wire == wire,
    orElse: () => PeriodCheckMove.unknown,
  );
}

/// Why a document has no entry in the books.
enum PeriodCheckBlock {
  unmappedRole('unmappedRole'),
  badAccount('badAccount'),
  unclassifiedTax('unclassifiedTax'),
  unbalanced('unbalanced'),
  missingRate('missingRate'),
  noIssuer('documents_without_issuer'),

  /// No reason was given, or one this build does not know.
  unknown('');

  const PeriodCheckBlock(this.wire);

  final String wire;

  /// The block named [wire], or [unknown].
  static PeriodCheckBlock of(String? wire) => values.firstWhere(
    (b) => b.wire == wire,
    orElse: () => PeriodCheckBlock.unknown,
  );
}
