// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4368 (CS6) -- a sold basket as the receipt printer prints it: the words of the reader's language and the amounts in
// the business's currency, taken from what the server priced and numbered, never recomputed here. A copy repeats the
// receipt and says it is one; it never repeats the payment.
import '../../../core/format/decimal_input.dart';
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/counter_till.dart';
import '../domain/escpos_receipt.dart';
import '../domain/till_offline.dart';

/// A sale as a receipt prints it: the business's name, what the server sold and priced, the lines as rung up, when, and
/// the cash given ([givenMinor]) and returned ([changeMinor]).
typedef TillSalePrint = ({String business, TillSold sold, TillDraft draft, List<TillLine> lines, DateTime at, int givenMinor, int changeMinor});

/// What the receipt of [sale] says; [copy] is the copy's number the server counted (#4476), null for the receipt as issued.
/// #4583 -- it names [customer], the member the sale was made to (empty for nobody named), and prints the customer's note.
ReceiptPrint tillReceiptOf({required AppLocalizations l10n, required AppFormat fmt, required TillSalePrint sale, required int? copy, String customer = ''}) {
  final (:business, :sold, :draft, :lines, :at, :givenMinor, :changeMinor) = sale;
  final money = fmt.moneyIn(sold.totals.currency);
  final separator = decimalSeparatorOf(fmt.locale);
  return ReceiptPrint(
    business: business,
    title: l10n.tillReceiptNumber(sold.number),
    issuedAt: fmt.dateTime(at),
    lines: [
      for (final (i, l) in lines.indexed)
        ReceiptPrintLine(
          label: l.name,
          amount: i < draft.lines.length ? money.formatMinor(draft.lines[i].grossMinor) : '',
          detail: l.quantity == '1' ? '' : '${l.quantity.replaceAll('.', separator)} ${l.unit}'.trim(),
          tracks: lineTracksOfSale(sold.tracksOf(i + 1)),
        ),
    ],
    taxLabel: l10n.tillReceiptTax,
    tax: money.formatMinor(sold.totals.taxMinor),
    totalLabel: l10n.tillPrintTotal,
    total: money.formatMinor(sold.totals.grossMinor),
    tenders: [ReceiptPrintTender(label: l10n.tillReceiptCash, amount: money.formatMinor(givenMinor))],
    changeLabel: changeMinor > 0 ? l10n.tillReceiptChange : '',
    change: changeMinor > 0 ? money.formatMinor(changeMinor) : '',
    copyMark: copy == null ? '' : l10n.tillReceiptCopy('$copy'),
    footer: l10n.tillReceiptThanks,
    note: draft.note,
    customer: customer.isEmpty ? '' : l10n.tillReceiptCustomer(customer),
  );
}

/// #4373 -- the receipt of [sale], recorded offline on this till in [currency]: it says so, with the sale's number on the till,
/// carries no receipt number (the server gives one when the sale is sent), and states the tax by VAT rate when every line
/// knows its rate. [copy] counts the prints after the first, on this device.
ReceiptPrint offlineReceiptOf({
  required AppLocalizations l10n,
  required AppFormat fmt,
  required ({String business, String currency}) till,
  required OfflineSale sale,
  required int? copy,
}) {
  final money = fmt.moneyIn(till.currency);
  final separator = decimalSeparatorOf(fmt.locale);
  final split = offlineVatSplit(sale.lines);
  String rateOf(String percent) => l10n.tillOfflineTaxAt(fmt.ratePercent(offlineRatePercent(percent)!));
  return ReceiptPrint(
    business: till.business,
    title: l10n.tillOfflineRecorded(sale.seq),
    issuedAt: fmt.dateTime(sale.occurredAt),
    lines: [
      for (final l in sale.lines)
        ReceiptPrintLine(
          label: l.name,
          amount: money.formatMinor(l.amountMinor),
          detail: l.quantity == '1' ? '' : l.quantity.replaceAll('.', separator),
        ),
    ],
    taxLabel: switch (split) {
      null => '',
      [final one] => rateOf(one.percent),
      _ => l10n.tillReceiptTax,
    },
    tax: split == null ? '' : money.formatMinor(split.fold(0, (a, t) => a + t.taxMinor)),
    taxSplit: [
      if (split != null && split.length > 1)
        for (final t in split) (label: rateOf(t.percent), amount: money.formatMinor(t.taxMinor)),
    ],
    totalLabel: l10n.tillPrintTotal,
    total: money.formatMinor(sale.totalMinor),
    tenders: [ReceiptPrintTender(label: l10n.tillReceiptCash, amount: money.formatMinor(sale.cashGivenMinor))],
    changeLabel: sale.changeMinor > 0 ? l10n.tillReceiptChange : '',
    change: sale.changeMinor > 0 ? money.formatMinor(sale.changeMinor) : '',
    copyMark: copy == null ? '' : l10n.tillReceiptCopy('$copy'),
    footer: l10n.tillOfflineNotSigned,
  );
}
