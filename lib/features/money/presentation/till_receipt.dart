// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4373 -- a sale recorded offline as the receipt printer prints it: the words of the reader's language and the amounts in
// the till's currency. A sale the server made prints from its frozen document (counterReceiptPrint, B6), never from here.
import '../../../core/format/decimal_input.dart';
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/escpos_receipt.dart';
import '../domain/till_offline.dart';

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
