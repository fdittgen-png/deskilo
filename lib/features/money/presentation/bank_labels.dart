// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 — the words of the bank statements: the formats a file is read
// as, where a movement stands, why an invoice is suggested, and why a
// file is refused.
import '../../../l10n/app_localizations.dart';
import '../domain/bank/bank_match.dart';
import '../domain/bank/bank_records.dart';
import '../domain/bank/bank_statement.dart';
import '../domain/bank/csv_statement.dart';
import '../domain/expense_category.dart';
import 'customer_name_text.dart';
import 'expense_category_names.dart';
import 'payment_method_labels.dart';

/// The words of a movement's kind (#5067), in the preview and, since #5205, on the stored line.
String bankLineKindLabel(AppLocalizations l10n, BankLineKind kind) => switch (kind) {
  BankLineKind.transfer => l10n.bankLineKindTransfer,
  BankLineKind.instantTransfer => l10n.bankLineKindInstantTransfer,
  BankLineKind.directDebit => l10n.bankLineKindDirectDebit,
  BankLineKind.returnedDirectDebit => l10n.bankLineKindReturnedDirectDebit,
  BankLineKind.card => l10n.bankLineKindCard,
  BankLineKind.cheque => l10n.bankLineKindCheque,
  BankLineKind.cashWithdrawal => l10n.bankLineKindCashWithdrawal,
  BankLineKind.fee => l10n.bankLineKindFee,
};

String bankFormatLabel(AppLocalizations l10n, BankFileFormat f) => switch (f) {
  BankFileFormat.camt053 => l10n.bankFormatCamt053,
  BankFileFormat.camt054 => l10n.bankFormatCamt054,
  BankFileFormat.camt052 => l10n.bankFormatCamt052,
  BankFileFormat.cfonb120 => l10n.bankFormatCfonb120,
  BankFileFormat.qif => l10n.bankFormatQif,
  BankFileFormat.mt940 => l10n.bankFormatMt940,
  BankFileFormat.coda => l10n.bankFormatCoda,
  BankFileFormat.ofx => l10n.bankFormatOfx,
  BankFileFormat.csv => l10n.bankFormatCsv,
};

/// Where [line] stands, in words; an open movement out says it is money
/// out, an open movement in says what it is waiting for. #5202 -- [money]
/// writes an amount of the line's currency: a debit partly mapped says how
/// much is left. Beside payments or something still open the entries booked from it are named with their amounts.
String bankLineStatusLabel(
  AppLocalizations l10n,
  StoredBankLine line, {
  Map<String, String> names = const {},
  String Function(int cents)? money,
  String Function(DateTime day)? date,
}) => [
  _standing(l10n, line, names: names, money: money, date: date),
  if (money != null && !_isBookedAlone(line))
    for (final e in line.booked.entries) '${bankEntryName(l10n, e, moneyIn: line.isMoneyIn)} ${money(e.amountCents)}',
].join(' · ');

/// Where [line] stands, without what else was booked from it.
String _standing(
  AppLocalizations l10n,
  StoredBankLine line, {
  required Map<String, String> names,
  required String Function(int cents)? money,
  required String Function(DateTime day)? date,
}) =>
    switch (line.status) {
      // Cash of a till, or a supplier's refund: whose, on which credit note, and what is still free of a movement partly used.
      BankLineStatus.open || BankLineStatus.matched when _carriesNoInvoice(line) =>
        _carriedLabel(l10n, line, money: money, date: date),
      BankLineStatus.open => _openLabel(l10n, line, money),
      // Several invoices, or something beside the one: how many, how much of the money, and what is still credit.
      BankLineStatus.recorded || BankLineStatus.pending || BankLineStatus.matched
          when money != null && line.declaredPayment == null && _isSplit(line) =>
        _allocatedLabel(l10n, line, money),
      BankLineStatus.review => l10n.bankLineReview,
      BankLineStatus.duplicate => l10n.bankLineDuplicate,
      // BK1 (#5213) -- attached to a payment a customer declared: who, and how many invoices it settled.
      BankLineStatus.recorded || BankLineStatus.matched when line.declaredPayment != null => l10n.bankLineDeclared(
        _payerOf(l10n, line.declaredPayment!, names),
        line.declaredPayment!.invoiceNumbers.length,
      ),
      // #5136 L3 -- a customer's payment with no invoice yet waits in Invoices.
      BankLineStatus.recorded when line.isCustomerPayment =>
        l10n.bankLineCustomerPayment(bankPayerName(l10n, line, names)),
      BankLineStatus.recorded => l10n.bankLineRecorded,
      BankLineStatus.pending => l10n.bankLinePending(_oneInvoice(line)),
      BankLineStatus.matched || BankLineStatus.reconciled when _isBookedAlone(line) =>
        l10n.bankLineBookedAs([for (final e in line.booked.entries) bankEntryName(l10n, e, moneyIn: line.isMoneyIn)].join(', ')),
      BankLineStatus.matched => l10n.bankLineMatched(_oneInvoice(line)),
      // BK1 (#5204) -- the refund paid on a credit note.
      BankLineStatus.reconciled when line.isRefund => _refundLabel(l10n, line, money: money, date: date),
      BankLineStatus.reconciled => l10n.bankLineReconciled,
      // #5136 L6, L8 -- the payout it is the arrival of; the kind it was set aside as.
      BankLineStatus.payout => l10n.bankLinePayout(
        bankPayoutProviderLabel(line.payout?.provider ?? ''),
        line.payout?.reference ?? '',
      ),
      // #5285 -- one side of a transfer between own accounts, #5286 or of a payment that came back: the other side.
      BankLineStatus.setAside when line.pairedLine != null && date != null =>
        _pairedLabel(l10n, line, line.pairedLine!, date),
      BankLineStatus.setAside => l10n.bankLineSetAside(
        bankSetAsideKindLabel(l10n, line.setAside?.kind ?? BankSetAsideKind.other),
      ),
    };

/// Whether [line] brought money that is in the books already, or a supplier's refund.
bool _carriesNoInvoice(StoredBankLine line) => line.supplierMoney.refunds.isNotEmpty || line.tillMoney.carries;

/// Whether [line] carries a cost or an income and nothing else.
bool _isBookedAlone(StoredBankLine line) =>
    line.booked.entries.isNotEmpty && line.payments.isEmpty && line.allocations.isEmpty && line.invoiceId == null;

/// What [entry] of a movement was booked as: the name of its category in the reader's language, interest and other
/// income, or own money put in ([moneyIn]) or taken out.
String bankEntryName(AppLocalizations l10n, BankLineEntry entry, {required bool moneyIn}) => switch (entry.kind) {
  BankEntryKind.income => l10n.bankEntryIncome,
  BankEntryKind.own => bankOwnMoneyName(l10n, moneyIn: moneyIn),
  BankEntryKind.cost ||
  BankEntryKind.fee => _filedName(l10n, id: entry.categoryId, code: entry.categoryCode, filed: entry.category),
};

/// The owner's own money: put in with money in, taken out with money out.
String bankOwnMoneyName(AppLocalizations l10n, {required bool moneyIn}) =>
    moneyIn ? l10n.acctKindOwnMoneyIn : l10n.acctKindOwnMoneyOut;

/// What an equal movement ended as last time: the category of its cost, interest and other income, own money that came in
/// ([moneyIn]) or went out as this one does, or the kind it was set aside as.
String bankLastTimeName(AppLocalizations l10n, BankLastTime last, {required bool moneyIn}) => switch (last) {
  BankLastTime(:final setAside?) => bankSetAsideKindLabel(l10n, setAside),
  BankLastTime(kind: BankEntryKind.income) => l10n.bankEntryIncome,
  BankLastTime(kind: BankEntryKind.own) => bankOwnMoneyName(l10n, moneyIn: moneyIn),
  _ => _filedName(l10n, id: last.categoryId, code: last.categoryCode, filed: last.category),
};

/// The name of a category as it was [filed] with an entry, in the reader's language where the app brings the category.
String _filedName(AppLocalizations l10n, {required String? id, required String code, required String filed}) => expenseCategoryName(
  l10n,
  ExpenseCategory(
    id: id ?? '',
    code: code,
    label: BuiltInExpenseCategory.codes.contains(filed) ? '' : filed,
    sortOrder: 0,
    builtIn: false,
    retired: false,
  ),
);

/// Why the open [line] waits, with the note when there is one; null when nobody put it aside to clarify.
String? bankToClarifyLabel(AppLocalizations l10n, StoredBankLine line) {
  final waits = line.booked.toClarify;
  if (waits == null) return null;
  return waits.note.isEmpty ? l10n.bankSetAsideKindToClarify : l10n.bankLineToClarify(waits.note);
}

/// Whether [line] says more than "settles this invoice": it paid several, or not all of it went to the one it names.
bool _isSplit(StoredBankLine line) =>
    line.allocations.isNotEmpty && (line.allocatedInvoices > 1 || line.allocatedCents != line.amountCents);

/// How many invoices [line] paid, how much of its money they took and what is still credit; a part that awaits
/// approval is said for the whole line.
String _allocatedLabel(AppLocalizations l10n, StoredBankLine line, String Function(int cents) money) {
  final said = line.leftOnLineCents > 0
      ? l10n.bankSpreadLine(line.allocatedInvoices, money(line.allocatedCents), money(line.leftOnLineCents))
      : l10n.bankLineAllocated(line.allocatedInvoices, money(line.allocatedCents), money(line.creditLeftCents ?? 0));
  return line.allocations.any((a) => a.pending) ? l10n.bankLineAllocatedPending(said) : said;
}

/// The number of the one invoice [line] settles. A customer's payment assigned later names it only in its parts.
String _oneInvoice(StoredBankLine line) => line.invoiceNumber ?? line.allocations.firstOrNull?.number ?? '';

/// What the movement [line] carries of a supplier's money: whose refund on which credit note, and what is still free.
String _supplierRefundLabel(AppLocalizations l10n, StoredBankLine line, String Function(int cents)? money) => [
  for (final r in line.supplierMoney.refunds) l10n.bankSupplierRefund(r.supplier, r.reference),
  if (line.supplierMoney.leftCents > 0 && money != null)
    l10n.bankLineLeftToMap(money(line.supplierMoney.leftCents), money(line.amountCents)),
].join(' · ');

/// The money that is in the books already, or the supplier's refund, that [line] brought.
String _carriedLabel(
  AppLocalizations l10n,
  StoredBankLine line, {
  required String Function(int cents)? money,
  required String Function(DateTime day)? date,
}) => line.tillMoney.carries
    ? _tillDepositLabel(l10n, line, money: money, date: date)
    : _supplierRefundLabel(l10n, line, money);

/// The card sales or the meal vouchers of [day] as every list names them: the till, where there is one, and the day.
String bankCardDayName(AppLocalizations l10n, TillCardDay day, String Function(DateTime day) date) =>
    switch ((day.kind == TillCardDay.mealVoucher, day.till)) {
      (false, '') => l10n.bankTillCardsDayOnly(date(day.day)),
      (false, final till) => l10n.bankTillCardsDay(till, date(day.day)),
      (true, '') => l10n.bankTillVoucherDayOnly(date(day.day)),
      (true, final till) => l10n.bankTillVoucherDay(till, date(day.day)),
    };

/// The payment [payment] as the page of a payout names it: who paid, how and when, and the invoices it paid.
String bankRecordedPaymentName(AppLocalizations l10n, RecordedPayment payment, String Function(DateTime day) date) => [
  payment.payer,
  ?paymentMethodLabelOf(l10n, payment.method),
  date(payment.paidOn),
  ...payment.invoiceNumbers,
].where((part) => part.isNotEmpty).join(' · ');

/// The bill [bill] by its supplier and the number the supplier gave it.
String bankFeeBillName(FeeBill bill) => [bill.supplier, bill.reference].where((part) => part.isNotEmpty).join(' ');

/// Money in the books already: the closings whose cash it is, the days of card sales and the payments it paid, what is still free of the movement, and the income booked beside it.
String _tillDepositLabel(
  AppLocalizations l10n,
  StoredBankLine line, {
  required String Function(int cents)? money,
  required String Function(DateTime day)? date,
}) => [
  if (date == null) ...[
    if (line.tillMoney.carriesCash) l10n.bankTillDepositUndated,
    if (line.tillMoney.cards.carries) l10n.bankTillCardsTitle,
  ] else ...[
    for (final d in line.tillMoney.deposits) l10n.bankTillDeposit(d.till, date(d.day)),
    for (final d in line.tillMoney.cards.days) bankCardDayName(l10n, d, date),
  ],
  if (line.tillMoney.recorded.payments.length case final count when count > 0) l10n.bankServicePayoutLine(count),
  for (final e in line.booked.entries) bankEntryName(l10n, e, moneyIn: line.isMoneyIn),
  if (line.leftBesideTillCents > 0 && money != null)
    l10n.bankLineLeftToMap(money(line.leftBesideTillCents), money(line.amountCents)),
].join(' · ');

/// An open movement: money in waiting, or money out; how much of it is left once partly mapped; the bill recorded from
/// it, waiting or approved.
String _openLabel(AppLocalizations l10n, StoredBankLine line, String Function(int cents)? money) {
  if (line.isMoneyIn) return l10n.bankLineOpen;
  if (line.isPartlyMapped && money != null) {
    return l10n.bankLineLeftToMap(money(line.leftCents), money(-line.amountCents));
  }
  return switch (line.lineBill?.state) {
    BankLineBillState.approved => l10n.bankLineBillApproved,
    null => l10n.bankLineMoneyOut,
    _ => l10n.bankLineBillAwaiting,
  };
}

/// BK1 (#5213) -- the customer who declared [p]: the server's name, else the member's.
String _payerOf(AppLocalizations l10n, DeclaredPayment p, Map<String, String> names) =>
    customerNameText(l10n, p.payer.isEmpty ? names[p.memberId] : p.payer);

/// The names the payment providers give themselves, in every language (as the event lines name them).
const _payoutProviderNames = {'stripe': 'Stripe', 'mollie': 'Mollie', 'paypal': 'PayPal'};

/// #5136 L6 -- a payout's provider by its name; one this build does not know by its wire name.
String bankPayoutProviderLabel(String wire) => _payoutProviderNames[wire] ?? wire;

/// #5136 L8 -- what a movement set aside is.
/// #5285 -- the other side of a transfer between own accounts: its account and day. #5286 -- of a payment out that
/// came back, the day of the other: the return's, or the payment's.
String _pairedLabel(AppLocalizations l10n, StoredBankLine line, BankPairLine other, String Function(DateTime day) date) =>
    switch (line.setAside?.kind) {
      BankSetAsideKind.returned when line.isMoneyIn => l10n.bankLineReturnOf(date(other.valueDate)),
      BankSetAsideKind.returned => l10n.bankLineCameBack(date(other.valueDate)),
      _ => l10n.bankLinePaired(other.account, date(other.valueDate)),
    };

String bankSetAsideKindLabel(AppLocalizations l10n, BankSetAsideKind k) => switch (k) {
  BankSetAsideKind.bankFee => l10n.bankSetAsideKindBankFee,
  BankSetAsideKind.tax => l10n.bankSetAsideKindTax,
  BankSetAsideKind.ownTransfer => l10n.bankSetAsideKindOwnTransfer,
  BankSetAsideKind.private => l10n.bankSetAsideKindPrivate,
  BankSetAsideKind.other => l10n.bankSetAsideKindOther,
  BankSetAsideKind.returned => l10n.bankSetAsideKindReturned,
  BankSetAsideKind.toClarify => l10n.bankSetAsideKindToClarify,
};

/// #5136 L5 -- why a bill is suggested for a movement out.
String bankBillBasisLabel(AppLocalizations l10n, BillMatchBasis b) => switch (b) {
  BillMatchBasis.iban => l10n.bankBillBasisIban,
  BillMatchBasis.name => l10n.bankBillBasisName,
};

String bankMatchBasisLabel(AppLocalizations l10n, BankMatchBasis b) =>
    switch (b) {
      BankMatchBasis.qrReference => l10n.bankBasisQrReference,
      BankMatchBasis.creditorReference => l10n.bankBasisCreditorReference,
      BankMatchBasis.invoiceNumber => l10n.bankBasisInvoiceNumber,
      BankMatchBasis.amount => l10n.bankBasisAmount,
    };

/// What an import did. #5136 -- [originalLost]: the statement is imported and its file could not be kept.
String bankImportedText(AppLocalizations l10n, BankImportResult result, {required bool originalLost}) {
  final said = result.repeated
      ? l10n.bankImportRepeated
      : l10n.bankImported(result.created, result.known, result.review);
  return originalLost ? l10n.bankImportedOriginalLost(said) : said;
}

/// Why a file was refused; nothing of it was imported.
String bankFileRefusal(
  AppLocalizations l10n,
  BankFileException e, {
  required BankFileFormat format,
  required int maxLines,
}) {
  final reason = switch (e.problem) {
    BankFileProblem.tooLarge => l10n.bankRefusedTooLarge,
    BankFileProblem.tooManyLines => l10n.bankRefusedTooManyLines(maxLines),
    BankFileProblem.malformed =>
      l10n.bankRefusedMalformed(bankFormatLabel(l10n, format)),
    BankFileProblem.missingAccount => l10n.bankRefusedMissingAccount,
    BankFileProblem.badAmount => l10n.bankRefusedBadAmount,
    BankFileProblem.badDate => l10n.bankRefusedBadDate,
    BankFileProblem.badCurrency => l10n.bankRefusedBadCurrency,
    BankFileProblem.empty => l10n.bankRefusedEmpty,
    BankFileProblem.tooLong => l10n.bankRefusedTooLong,
    BankFileProblem.severalAccounts => l10n.bankRefusedSeveralAccounts,
  };
  final line = e.line;
  return line == null ? reason : l10n.bankRefusedAtLine(reason, line);
}

/// A day the way [p] writes it, for the person to recognise their file.
String bankCsvDateExample(BankCsvDatePattern p) => switch (p) {
  BankCsvDatePattern.isoDay => '2026-01-31',
  BankCsvDatePattern.dayMonthYearDot => '31.01.2026',
  BankCsvDatePattern.dayMonthYearSlash => '31/01/2026',
  BankCsvDatePattern.monthDayYearSlash => '01/31/2026',
};

/// The credit note a movement out paid back; when more is still to pay back, also which part of it the movement was.
String _refundLabel(
  AppLocalizations l10n,
  StoredBankLine line, {
  required String Function(int cents)? money,
  required String Function(DateTime day)? date,
}) {
  final note = l10n.bankLineRefund(line.invoiceNumber ?? '');
  return switch (line.refund) {
    BankRefundPart(:final amountCents, :final refundedOn?, :final leftCents) when leftCents > 0 && money != null && date != null =>
      '$note · ${l10n.bankOutRefundPart(money(amountCents), date(refundedOn), money(leftCents))}',
    _ => note,
  };
}

/// Who paid [line]: the name the lists show, else the one the server wrote with the line; whoever has neither is said to
/// have no name. A recording has replaced both before they come here.
String bankPayerName(AppLocalizations l10n, StoredBankLine line, Map<String, String> names) {
  final shown = names[line.paymentMemberId] ?? '';
  return customerNameText(l10n, shown.trim().isEmpty ? line.paymentMemberName : shown);
}
