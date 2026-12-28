// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4481 -- the till's documents through the browser's print dialog: the receipt or the day report as a PDF on the roll
// the till printer setting names (80 or 58 mm), in the business's design when it made one, else the roll's default.
// The words and amounts are the receipt printer's own (ReceiptPrint), so the page says what the roll says. A frozen
// receipt read back prints from its document, never recomputed.
import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/files/pdf_print.dart';
import '../../../core/format/decimal_input.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/state/policy_read.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/counter_book.dart' show TenderKind;
import '../domain/counter_receipt_document.dart';
import '../domain/escpos_receipt.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/report_letter_layouts.dart';
import '../domain/report_till_layouts.dart';
import '../domain/till_printer_settings.dart';
import '../domain/till_report_data.dart';
import '../providers/money_providers.dart';
import '../providers/till_providers.dart' show tillCustomersProvider;
import 'design_fallbacks.dart';
import 'invoice_documents.dart';
import 'report_layout_actions.dart';
import 'till_drawer/day_report_view.dart' show dayTenderName;
import 'till_tse_lines.dart';

/// The roll the till printer setting names: 58 mm below 80.
@visibleForTesting
Paper tillRollOf(TillPrinterSettings settings) =>
    settings.paperMm >= 80 ? Paper.roll80 : Paper.roll58;

/// Opens the print dialog on the till's document [kindId] (`till_receipt` or `till_day_report`) saying [receipt], on
/// the roll [settings] names. A design of the business's own that is refused is reported and the roll's default printed;
/// throws when that could not be made either, so the caller says it was not printed. [watermark] is the mark of a test
/// installation (`developmentMark`), '' from a real business.
Future<void> printTillDocument(
  WidgetRef ref, {
  required String kindId,
  required ReceiptPrint receipt,
  required TillPrinterSettings settings,
  required String watermark,
}) async {
  final roll = tillRollOf(settings);
  final template = await _designOf(ref);
  final xml = resolveTillLayoutXml(template, kindId, roll: roll)!;
  Future<Uint8List?> printed(String layoutXml) => tryLayoutPdf(
    layoutXml: layoutXml,
    data: tillReportData(receipt),
    what: kindId,
    print: LayoutPrint(documentTitle: receipt.title, pageLabel: '', watermark: watermark),
    font: (asset) async => pw.Font.ttf(await rootBundle.load(asset)),
  );
  var bytes = await printed(xml);
  if (bytes == null && template.layoutFor(kindId) != null) {
    bytes = await printed(defaultTillLayoutXml(kindId, paper: roll));
    // said only of a paper that came out: without one the caller says that nothing was printed
    if (bytes != null) designFallbacks.add();
  }
  if (bytes == null) throw StateError('the $kindId PDF could not be made');
  await ref.read(pdfPrinterProvider)(bytes, name: receipt.title);
}

/// #4367 -- the day report on an A4 sheet, to be filed with the books: the A4 layout of the same report kind (a business's
/// own design of the day report is its roll's), with the [watermark] of a test installation. Throws when the document
/// could not be made.
Future<Uint8List> dayReportA4Pdf(ReceiptPrint receipt, {required String watermark}) async {
  final bytes = await tryLayoutPdf(
    layoutXml: defaultTillLayoutXml('till_day_report', paper: Paper.a4),
    data: tillReportData(receipt),
    what: 'till_day_report',
    print: LayoutPrint(documentTitle: receipt.title, pageLabel: '', watermark: watermark),
    font: (asset) async => pw.Font.ttf(await rootBundle.load(asset)),
  );
  if (bytes == null) throw StateError('the A4 day report could not be made');
  return bytes;
}

/// The business's design: the till never watched it, so it is read before the document is made (#3742: a failed read
/// is asked again, a running one awaited), then taken as every document takes it ([invoicePdfTemplateFor]: none where
/// the business does not design its documents).
Future<InvoicePdfTemplate> _designOf(WidgetRef ref) async {
  await readPolicy(
    ref,
    invoicePdfTemplateProvider,
    invoicePdfTemplateProvider.future,
  );
  return invoicePdfTemplateFor(ref);
}

/// #4873 -- how [doc] was paid, as the receipt says it: each accepted tender with its name and amount (a cash tender with
/// the cash handed over, where the till said it), and the change given back (empty for none).
({List<ReceiptPrintTender> tenders, String change}) counterReceiptPaid(AppLocalizations l10n, AppFormat fmt, CounterReceiptDocument doc) {
  final money = fmt.moneyIn(doc.currency);
  final change = doc.paid.fold(0, (sum, t) => sum + (t.changeMinor ?? 0));
  return (
    tenders: [
      for (final t in doc.paid)
        ReceiptPrintTender(
          label: TenderKind.of(t.kind) == TenderKind.cash ? l10n.tillReceiptCash : dayTenderName(l10n, t.kind),
          amount: money.formatMinor(doc.direction * (t.cashGivenMinor ?? t.amountMinor)),
        ),
    ],
    change: change > 0 ? money.formatMinor(change) : '',
  );
}

/// What a payment of an invoice is for, in words: the invoice paid, or the invoice whose payment is given back; null for a
/// sale or a correction.
String? counterReceiptPaymentText(AppLocalizations l10n, CounterReceiptDocument doc) => switch (doc.invoicePayment) {
  null => null,
  CounterReceiptInvoicePayment(takenBack: true, :final invoiceNumber) => l10n.tillReceiptPaymentBack(invoiceNumber),
  CounterReceiptInvoicePayment(:final invoiceNumber) => l10n.tillReceiptPaysInvoice(invoiceNumber),
};

/// #4583, #4873 -- the names a receipt prints: the member it was sold to and who made the sale; empty for none.
typedef ReceiptPeople = ({String customer, String seller});

/// #4583, #4873 -- the name of the member [id] of [workspaceId] (the customer, or who made the sale), from the business's
/// members; empty for nobody named or a member not read.
String counterReceiptMemberName(WidgetRef ref, String workspaceId, String? id) {
  if (id == null) return '';
  final members = ref.read(tillCustomersProvider(workspaceId)).value ?? const []; // empty-ok: unread members only leave the receipt unnamed
  return members.where((m) => m.id == id).firstOrNull?.name ?? '';
}

/// What a frozen receipt carries of its fiscal record, as every way out of the counter says it (the print, the view, the
/// share): a German sale's TSE values as returned, or its outage (#4369), and the QR code's data; none elsewhere.
({List<String> lines, String qr}) counterReceiptFiscal(AppLocalizations l10n, CounterReceiptDocument doc) => (
  lines: switch (doc.tse) { final tse? => tseReceiptLines(l10n, tse), null => const <String>[] },
  qr: doc.tse?.qrCodeData ?? '',
);

/// The one receipt builder (B6): what the frozen receipt [doc] of [business] prints -- the first print right after the
/// sale ([copy] null), and each copy under the number [copy] the server counted. The first print reads the same frozen
/// document as the view, the share and the copies, so none of them can say less than another. #4583 -- who it was sold
/// to and #4873 who made it are [people].
ReceiptPrint counterReceiptPrint(
  AppLocalizations l10n,
  AppFormat fmt,
  CounterReceiptDocument doc, {
  required String business,
  required int? copy,
  ReceiptPeople people = (customer: '', seller: ''),
}) {
  final (:customer, :seller) = people;
  final money = fmt.moneyIn(doc.currency);
  final separator = decimalSeparatorOf(fmt.locale);
  final paid = counterReceiptPaid(l10n, fmt, doc);
  final fiscal = counterReceiptFiscal(l10n, doc);
  return ReceiptPrint(
    business: business,
    title: l10n.tillReceiptNumber(doc.number),
    issuedAt: doc.issuedAt == null ? '' : fmt.dateTime(doc.issuedAt!),
    lines: [
      if (counterReceiptPaymentText(l10n, doc) case final what?)
        ReceiptPrintLine(
          label: what,
          amount: money.formatMinor(doc.totals.grossMinor),
          detail: doc.corrects == null ? '' : l10n.tillReceiptCorrects(doc.corrects!.number),
        ),
      for (final l in doc.lines)
        ReceiptPrintLine(
          label: l.returned ? l10n.tillReturnedLabel(l.label) : l.label,
          amount: money.formatMinor(l.grossMinor),
          detail: l.quantity == '1'
              ? ''
              : '${l.quantity.replaceAll('.', separator)} ${l.unit}'.trim(),
          tracks: l.tracks,
        ),
    ],
    // a payment of an invoice says no tax: it stood on the invoice
    taxLabel: doc.invoicePayment == null ? l10n.tillReceiptTax : '',
    tax: doc.invoicePayment == null ? money.formatMinor(doc.totals.taxMinor) : '',
    // #4373 -- by VAT rate when the receipt holds more than one
    taxSplit: [
      if (doc.taxBreakdown.length > 1)
        for (final t in doc.taxBreakdown)
          (label: l10n.tillOfflineTaxAt(t.rate == null ? t.percent : fmt.ratePercent(t.rate!)), amount: money.formatMinor(t.taxMinor)),
    ],
    totalLabel: l10n.tillPrintTotal,
    total: money.formatMinor(doc.totals.grossMinor),
    tenders: paid.tenders,
    changeLabel: paid.change.isEmpty ? '' : l10n.tillReceiptChange,
    change: paid.change,
    copyMark: copy == null ? '' : l10n.tillReceiptCopy('$copy'),
    footer: l10n.tillReceiptThanks,
    note: doc.note,
    customer: customer.isEmpty ? '' : l10n.tillReceiptCustomer(customer),
    seller: seller.isEmpty ? '' : l10n.tillReceiptSeller(seller),
    // #4369 -- a German sale prints what its TSE signed, as returned, and its QR code; or the outage
    fiscal: fiscal.lines,
    qr: fiscal.qr,
  );
}
