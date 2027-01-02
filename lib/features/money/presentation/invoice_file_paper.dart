// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One invoice's paper in a file: the document a customer receives, and each
// invoice that it regrouped. All of them come from here, so the pages behind a
// collective invoice are the pages of an invoice of its own.
import 'dart:typed_data';

import 'package:deskilo_document_model/layout_units.dart' show LayoutException;
import 'package:deskilo_document_model/paper.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/i18n/money_format.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/address_window.dart';
import '../domain/invoice_line_text.dart';
import '../domain/invoice_pdf.dart';
import '../domain/invoice_pdf_sheet.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/invoice_report.dart';
import '../domain/seller_address.dart';
import '../providers/money_workspace_seam.dart';
import 'design_fallbacks.dart';
import 'invoice_document_locale.dart';
import 'invoice_paper_data.dart';
import 'invoice_payment_code.dart' show paymentCodeName;
import 'invoice_pdf_file_options.dart';
import 'invoice_pdf_file_parts.dart';
import 'invoice_sheet_mentions.dart';
import 'period_label.dart';
import 'printed_design.dart';
import 'report_layout_actions.dart';
import 'report_strings_l10n.dart';

/// A font of the app, read from [asset] for a document.
Future<pw.Font> documentFont(String asset) async => pw.Font.ttf(await rootBundle.load(asset));

/// What every paper of one file shares: the language it is written in and the
/// fonts, so a further page reads as the first one does.
class InvoiceFileStyle {
  InvoiceFileStyle({
    required this.l10n,
    required this.locale,
    required this.template,
    required this.baseFont,
    required this.boldFont,
    required this.paper,
  });

  final AppLocalizations l10n;
  final DocumentLocale locale;

  /// The business's designs and texts, for the language of the file.
  final InvoicePdfTemplate template;
  final pw.Font baseFont;
  final pw.Font boldFont;

  /// The paper of every sheet: the one the front invoice froze.
  final Paper paper;

  late final ReportStrings said = documentStringsIn(l10n, locale);
  late final pw.ThemeData theme = pw.ThemeData.withFont(base: baseFont, bold: boldFont);
}

/// The paper of [invoice] in a file of [style], from its own [options].
class InvoiceFilePaper {
  /// The paper that the file is about, with the payment [code] and the
  /// [qrPage] when it has them.
  InvoiceFilePaper(this.style, this.invoice, this.options, {this.code, this.qrPage})
    : stamp = options.settledIn,
      _behind = false;

  /// The paper of [further], printed behind the invoice [front] that took it
  /// over and stamped with the number of that one. It is not in the window of
  /// an envelope and asks for no payment.
  InvoiceFilePaper.behind(this.style, RegroupedInvoice further, {required Invoice front})
    : invoice = further.invoice,
      options = further.options,
      code = null,
      qrPage = null,
      stamp = style.l10n.invoicePdfSettledIn(front.number),
      _behind = true;

  final InvoiceFileStyle style;
  final Invoice invoice;
  final InvoicePdfFileOptions options;
  final pw.Widget? code;
  final pw.Page? qrPage;

  /// Which invoice took this one over, as the word across its pages; '' for
  /// an invoice that stands for itself.
  final String stamp;
  final bool _behind;

  String get _language => style.locale.language;

  /// What the invoice covers, in the words of the document.
  late final String periodLabel = invoicePeriodLabelOf(_language, invoice);

  /// What its design is filled with.
  late final Map<String, Object?> data = {
    ...invoicePaperData(style.said, invoice, options),
    if (code != null) paymentCodeName: true,
  };

  late final InvoicePdfStrings strings = invoicePdfStringsOf(
    invoice,
    settledIn: stamp,
    development: options.workspace?.isDevelopment ?? false,
    l10n: style.l10n,
    localeName: _language,
  );

  /// What a trace calls it. Not the file's name: it holds the customer's,
  /// which has no place in a trace.
  String get what => invoice.number.isEmpty ? 'a proforma of $periodLabel' : invoice.number;

  /// The plain sheet, where no design renders, says the same of the seller.
  late final Invoice _onSheet = invoice.copyWith(
    workspaceAddress: invoiceSellerBlock(style.said, invoice, options.workspace),
    issuerName: options.people.issuedBy,
  );

  /// What the paper says of the invoice, before any design: a layout and the
  /// bands both print into the file and between the legal parts made from it.
  InvoicePdfRequest request([InvoiceReport? report, Map<String, Uint8List> reportImages = const {}]) {
    final formatLocale = style.locale.formatLocale;
    final words = reportStringsOf(style.l10n, formatLocale: formatLocale);
    final dateFormat = DateFormat.yMMMd(_language);
    final association = InvoiceLegal.fromJson(options.workspace?.invoiceLegal ?? const {}).isAssociation;
    final features = effectiveFeatures(resolveEnabledFeatures(options.workspace?.featureFlags ?? const {}));
    return InvoicePdfRequest(
      qrBillPage: qrPage,
      paymentCode: code,
      addressWindow: _behind ? AddressWindow.off : invoiceAddressWindowOf(options, features),
      paper: style.paper,
      invoice: _onSheet,
      mentions: plainSheetMentions(data,
          l10n: style.l10n, printed: _onSheet, creditReason: strings.creditReason),
      balance: options.balance,
      reportImages: reportImages,
      lineText: (line) => invoiceLineTextFor(words, invoice, line, liveAssociation: association),
      activityText: (entry) => annexEntryText(words, entry),
      strings: strings,
      // every amount names a shared symbol's currency by its code, on the
      // banded sheet as on a layout
      money: documentMoneyFormat(invoice.currency, locale: formatLocale).formatMinor,
      dateLabel: dateFormat.format(invoice.issuedAt),
      // a day that cannot be read is printed as it is stored: it must not keep the invoice from being printed
      dayText: (day) => switch (DateTime.tryParse(day)) { final at? => dateFormat.format(at), null => day },
      // the stored title is the raw period ('2026-07'), never printed
      periodLabel: invoicePeriodText(style.said, invoice, dateFormat),
      proforma: options.proforma,
      copy: options.copy,
      facturXml: options.facturXml,
      colorProfile: options.colorProfile,
      report: report,
      baseFont: style.baseFont,
      boldFont: style.boldFont,
    );
  }

  /// The invoice printed by the bands of [design], as the screen shows it: the
  /// address alone goes to the window where the sheet has one.
  Future<BandedInvoicePaper> onBands(BandDesign design) async {
    final windowed = InvoiceSheet(request(), style.theme).windowOn;
    final texted = withOwnerTexts({...data, if (windowed) 'address_window': true}, style.template.texts);
    final filled = filledBands(design, texted);
    return BandedInvoicePaper(
      what: what,
      own: filled.own,
      banded: request(filled.report, await reportImagesOf(filled.report, options.reportImage)),
      flowing: () {
        final shipped = filled.own
            ? renderReportBands(bands: design.shipped, data: texted)!
            : filled.report;
        return request(RenderedReport(
          header: shipped.header,
          body: [...shipped.body, ...shipped.footer],
          footer: const [],
        ));
      },
    );
  }
}

/// An invoice on its bands, with what stands in for them where a page has no
/// room.
class BandedInvoicePaper {
  const BandedInvoicePaper({required this.what, required this.own, required this.banded, required this.flowing});

  /// What a trace calls it.
  final String what;

  /// Whether the bands are the business's own.
  final bool own;

  /// The invoice as its bands print it.
  final InvoicePdfRequest banded;

  /// The shipped bands with their clauses after the totals, which break over
  /// pages, where the foot of a page has no room for them.
  final InvoicePdfRequest Function() flowing;

  /// What of it a page has room for: [banded], or [flowing]. Only a design of
  /// the business's own that gives way is traced and reported.
  Future<InvoicePdfRequest> fitted() async {
    try {
      await buildInvoicePdf(banded);
      return banded;
    } on LayoutException catch (e, st) {
      if (own) {
        traceRefusedDesign('report bands for $what', e, st, instead: 'printing the shipped bands');
        designFallbacks.add();
      }
      return flowing();
    }
  }
}

/// The PDF of [front] with the invoices of [behind] it. An invoice whose bands
/// find no room gives way alone; the others keep their design.
Future<List<int>> bandedInvoicePdf(BandedInvoicePaper front, List<BandedInvoicePaper> behind) async {
  try {
    return await buildInvoicePdf(front.banded, behind: [for (final paper in behind) paper.banded]);
  } on LayoutException catch (e, st) {
    // which of them it was is asked one by one, and each says it itself; the error names values of the design, so only its kind is kept
    TraceLogger.instance.log(TraceLevel.debug, 'money', 'no room in a file of several invoices (${e.error.name})', stackTrace: st);
    final fitted = [for (final paper in [front, ...behind]) await paper.fitted()];
    return buildInvoicePdf(fitted.first, behind: fitted.sublist(1));
  }
}
