// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:deskilo_document_pdf/page_flow.dart';
import 'package:deskilo_document_pdf/paper_format.dart';
import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:deskilo_document_pdf/report_block_widgets.dart';
import 'package:deskilo_document_pdf/report_page_footer.dart';
import 'package:deskilo_document_pdf/report_watermark.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/i18n/rate_format.dart';
import 'address_window.dart';
import 'credit_transfer_code_pdf.dart';
import 'invoice_pdf.dart';
import 'invoice_pdf_body.dart';
import 'invoice_pdf_mentions.dart';
import 'invoice_pdf_style.dart';
import 'invoice_report.dart';
import 'invoice_sales_tax.dart';

/// #837 — ONE invoice's sheets. Used for the document itself and then once
/// per appended reference, so every annex starts on a fresh page and can
/// never overlap the pages before it. One method per part of the sheet.
class InvoiceSheet {
  InvoiceSheet(
    this.request,
    this.theme, {
    required this.invoice,
    required this.proforma,
    required this.copy,
    required this.report,
    required this.dateLabel,
    required this.periodLabel,
    this.watermarkOverride,
    this.mentions = const [],
    // #869 — only the sheet that goes in the envelope carries the
    // address window; an annex is documentation behind it.
    this.primary = false,
  });

  /// The sheet of the invoice [request] is about, the one that goes in the
  /// envelope; the invoices behind it are sheets of their own.
  InvoiceSheet.primary(this.request, this.theme)
      : invoice = request.invoice,
        proforma = request.proforma,
        copy = request.copy,
        report = request.report,
        dateLabel = request.dateLabel,
        periodLabel = request.periodLabel,
        watermarkOverride = null,
        mentions = request.mentions,
        primary = true;

  final InvoicePdfRequest request;
  final pw.ThemeData theme;
  final Invoice invoice;
  final bool proforma;
  final bool copy;
  final InvoiceReport? report;
  final String dateLabel;
  final String periodLabel;
  final String? watermarkOverride;

  /// The lines required by law this sheet prints when no [report] does.
  final List<String> mentions;
  final bool primary;

  InvoicePdfStrings get strings => request.strings;
  AddressWindow get addressWindow => request.addressWindow;
  Map<String, Uint8List> get reportImages => request.reportImages;
  String Function(int cents) get money => request.money;
  String Function(InvoiceLine line) get lineText => request.lineText;
  String Function(InvoiceDetailEntry entry) get activityText =>
      request.activityText;

  /// #3981 — the window is used when the recipient fits its field; one
  /// that does not is printed whole in the flow, as when the window is off
  /// for the document, and the field stays empty.
  late final bool windowOn = primary && addressWindow.isOn && _recipientFits;

  bool get _recipientFits => addressFitsField(
        name: invoice.clientName,
        address: invoice.memberAddress,
        widthPt: _field.widthPt,
        heightPt: _field.heightPt,
        fontSize: _field.fontSizePt,
        theme: theme,
      );

  /// #3981 — the address field of the window on the document's paper.
  AddressField get _field => addressWindow.fieldOn(request.paper);
  String get numberLine => proforma
      ? (invoice.number.isEmpty
          ? strings.proforma
          : '${strings.proforma} · ${invoice.number}')
      : strings.titleLine(invoice.number);
  String get issuedOnLine => strings.issuedOnLine(dateLabel);
  String get issuedByLine => strings.issuedByLine(invoice.issuerName);
  String get replacesLine => strings.replacesLine(invoice.replacesNumber);

  int get chargesCents => invoice.lines
      .where((l) => l.amountCents > 0)
      .fold(0, (sum, l) => sum + l.amountCents);
  int get paymentsCents => invoice.lines
      .where((l) => l.amountCents < 0)
      .fold(0, (sum, l) => sum + l.amountCents);
  // The VAT contained in the charges (0072). Prices are VAT-inclusive, so
  // the breakdown EXPLAINS the total rather than adding to it — which is
  // why the net sits above the charges line, not beside it.
  List<InvoiceVatTotal> get vatTotals =>
      invoice.vatTotals.where((t) => t.vatCents > 0).toList();
  bool get showVat => vatTotals.isNotEmpty;

  /// The per-line rate column: VAT documents only (a sales-tax line quotes a net price).
  bool get showRates => showVat && !invoice.isSalesTax;

  /// '20 %', '5.5 %' — beside the caption, so one row reads 'VAT 20 %'.
  String ratePercent(double percent) =>
      ratePercentText(percent, locale: strings.formatLocale);

  late final List<pw.Widget> headerWidgets = _headerWidgets();
  late final List<pw.Widget> windowHeaderWidgets = _windowHeaderWidgets();
  late final List<pw.Widget> footerWidgets = _footerWidgets();
  late final pw.Widget continuationHeader = _continuationHeader();
  late final InvoiceSheetBody _sections = InvoiceSheetBody(this);
  late final pw.Widget windowRecipient = addressWindowRecipient(
      name: invoice.clientName,
      address: invoice.memberAddress,
      fontSize: _field.fontSizePt);

  // An erroneous invoice must be unmistakable even at arm's length, or
  // photocopied, or seen upside down on someone's desk (0071): the word
  // runs across the whole sheet, diagonally, BEHIND the content — every
  // page of it, annex included.
  // #837 — an appended reference carries the stamp that says where it
  // went; everything else follows the document's own state.
  // #917 — the development mark is absolute: even an appended annex,
  // which normally carries the stamp saying where it went, is first of
  // all a page that is not real.
  late final String watermark = _stamp();
  String _stamp() =>strings.development.isNotEmpty
        ? strings.development.toUpperCase()
        : watermarkOverride ??
            invoiceWatermark(
              strings,
              proforma: proforma,
              voided: invoice.isVoided,
              copy: copy,
            );

  /// #470: the header band replaces the letterhead wholesale.
  List<pw.Widget> _headerWidgets() {
    final report = this.report;
    return report == null
        ? <pw.Widget>[
          // ── Letterhead ────────────────────────────────────────────
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    PdfText(invoice.workspaceName,
                        style: pw.TextStyle(
                            fontSize: 20,
                            fontWeight: pw.FontWeight.bold,
                            color: pdfInk)),
                    if (invoice.workspaceAddress.isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 3),
                        child: PdfText(invoice.workspaceAddress,
                            style: const pw.TextStyle(
                                fontSize: 9, color: pdfMuted)),
                      ),
                  ],
                ),
              ),
              // #873 — with a window envelope the identification block
              // does NOT sit up here: the spec puts it under the sender
              // at 90 mm, so it is the first thing in the flow instead.
              if (windowOn)
                pw.SizedBox()
              else
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  PdfText(numberLine,
                      style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                          color: pdfAccent)),
                  pw.SizedBox(height: 3),
                  PdfText(issuedOnLine,
                      style: const pw.TextStyle(fontSize: 9, color: pdfMuted)),
                  if (invoice.issuerName.isNotEmpty)
                    PdfText(issuedByLine,
                      style: const pw.TextStyle(fontSize: 9, color: pdfMuted)),
                  if (invoice.replacesNumber.isNotEmpty)
                    PdfText(replacesLine,
                        style:
                            const pw.TextStyle(fontSize: 9, color: pdfMuted)),
                  if (strings.creditReason.isNotEmpty)
                    PdfText(strings.creditReason,
                        style:
                            const pw.TextStyle(fontSize: 9, color: pdfMuted)),
                ],
              ),
            ],
          ),
          pw.Container(
              margin: const pw.EdgeInsets.symmetric(vertical: 14),
              height: 2,
              color: pdfAccent),
        ]
        : reportBlockWidgets(report.header, images: reportImages);
  }

  /// #923 — inside the envelope's 25 mm sender band a picture the design
  /// did not size gets a ceiling, so the letterhead fits instead of
  /// being cut off at the top where the logo lives.
  List<pw.Widget> _windowHeaderWidgets() {
    final report = this.report;
    return report == null
        ? headerWidgets
        : reportBlockWidgets(report.header,
            images: reportImages, maxImageHeight: senderLogoMaxHeight);
  }

  List<pw.Widget> _footerWidgets() {
    final report = this.report;
    return report == null
        ? const <pw.Widget>[]
        : reportBlockWidgets(report.footer, images: reportImages);
  }

  /// #872 — what a page 2 says when the design does not say it: the
  /// document's own title and number over a hairline. Enough to pair a
  /// loose sheet with the invoice it belongs to, and nothing more.
  pw.Widget _continuationHeader() {
    final report = this.report;
    return report != null &&
            report.continuation.isNotEmpty
        ? pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: reportBlockWidgets(report.continuation,
                images: reportImages),
          )
        : pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 12),
            padding: const pw.EdgeInsets.only(bottom: 4),
            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: pdfHairline)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                PdfText(invoice.workspaceName,
                    style: const pw.TextStyle(fontSize: 8, color: pdfMuted)),
                PdfText(numberLine,
                    style: const pw.TextStyle(fontSize: 8, color: pdfMuted)),
              ],
            ),
          );
  }

  /// Adds this invoice's sheet to [doc].
  void addTo(pw.Document doc) {
    final pageTheme = _pageTheme();
    final flow = PageFlow.on(pageTheme);
    doc.addPage(
      pw.MultiPage(
        pageTheme: pageTheme,
        maxPages: endlessPages,
        // #872 — the letterhead is page furniture, not flow: page one
        // carries it (and reserves the envelope window under it), every
        // later page carries the short strip that says which document
        // this is instead of repeating an address block nobody rereads.
        header: (context) {
          flow.turn(context);
          return _header(context);
        },
        // #872 — and the footer is pinned to EVERY page, so the terms,
        // the account to pay into and the page number are on whichever
        // sheet the reader is holding.
        footer: (context) => reportPageFooter(context,
            content: footerWidgets, pageLabel: strings.page),
        build: (context) => flow.fit(context, _body(context),
            head: [_continuationHeader()], foot: [..._footerWidgets(), pageNumberBand()]),
      ),
    );
  }

  pw.PageTheme _pageTheme() => pw.PageTheme(
          pageFormat: pdfPageFormatOf(request.paper),
          theme: theme,
          // #873 — 20 mm all round: the sender block sits at 20 mm
          // from the top and left edges, which the spec fixes.
          margin: const pw.EdgeInsets.all(pageMargin),
          buildBackground: !windowOn
              ? null
              : (context) => addressWindowBackground(
                    addressWindow,
                    paper: request.paper,
                    pageNumber: context.pageNumber,
                    child: windowRecipient,
                  ),
          buildForeground: reportWatermarkForeground(watermark),
        );

  pw.Widget _header(pw.Context context) => context.pageNumber == 1
            ? pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  if (windowOn)
                    // The sender block owns 20 mm → 45 mm, and the flow
                    // resumes at 90 mm: below the 85 × 40 mm aperture
                    // AND below the tolerance band under it.
                    //
                    // #923 — 25 mm is not much, and a letterhead with a
                    // LOGO in it is taller than that. Left to overflow,
                    // the column was clipped and the logo — the first
                    // thing in the band — vanished, while the text lines
                    // under it survived: the owner saw their mark in the
                    // quick view and the designer, and never on the
                    // document. The band is fixed by the envelope spec
                    // and cannot grow, so the letterhead SCALES to fit
                    // it instead of being cut off.
                    //
                    // #965 — capping the picture was not enough: a
                    // heading, a blank line, the logo and three lines of
                    // identity still overran the band, and this time the
                    // logo AND the lines under it vanished while the
                    // heading survived. The band now really scales: the
                    // whole letterhead is laid out at page width and
                    // shrunk uniformly until it fits, so everything the
                    // design says is on the page, smaller if it must be.
                    pw.SizedBox(
                      height: _field.senderLimitPt - pageMargin,
                      child: pw.FittedBox(
                        fit: pw.BoxFit.scaleDown,
                        alignment: pw.Alignment.topLeft,
                        child: pw.SizedBox(
                          width: context.page.pageFormat.availableWidth,
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                            mainAxisSize: pw.MainAxisSize.min,
                            children: windowHeaderWidgets,
                          ),
                        ),
                      ),
                    )
                  else
                    ...headerWidgets,
                  if (windowOn)
                    pw.SizedBox(
                        height: _field.flowResumePt - _field.senderLimitPt),
                ],
              )
            : continuationHeader;

  List<pw.Widget> _body(pw.Context context) {
    final report = this.report;
    final code = primary ? request.paymentCode : null;
    return [
      ..._identification(),
      ...legalBefore,
      // #470: the body band replaces billed-to, positions and
      // totals — the detail band of the report.
      ...(report == null
          ? <pw.Widget>[
              _sections.billedTo(),
              pw.SizedBox(height: 16),
              _sections.positions(),
              pw.SizedBox(height: 10),
              if (code == null) _sections.totals() else besidePaymentCode([_sections.totals()], code),
              ...sheetMentions(mentions),
            ]
          : bodyWithPaymentCode(report.body, code, images: reportImages)),
      ...legalAfter,
      pw.SizedBox(height: 24),
      ..._signature(),
    ];
  }

  /// #873 — "Facture", its number and the dates, at 90 mm: the first thing
  /// under the address field, as the spec requires.
  List<pw.Widget> _identification() {
    if (!(windowOn && report == null)) return const <pw.Widget>[];
    return [
            PdfText(numberLine,
                style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    color: pdfAccent)),
            pw.SizedBox(height: 3),
            PdfText(issuedOnLine,
                style: const pw.TextStyle(fontSize: 9, color: pdfMuted)),
            if (invoice.issuerName.isNotEmpty)
              PdfText(issuedByLine,
                style: const pw.TextStyle(fontSize: 9, color: pdfMuted)),
            if (invoice.replacesNumber.isNotEmpty)
              PdfText(replacesLine,
                  style: const pw.TextStyle(fontSize: 9, color: pdfMuted)),
            if (strings.creditReason.isNotEmpty)
              PdfText(strings.creditReason,
                  style: const pw.TextStyle(fontSize: 9, color: pdfMuted)),
            pw.SizedBox(height: 12),
    ];
  }

  /// What stands before the body of every design, a business's own layout too:
  /// the sentence that a voided invoice is void, and since when (0061).
  List<pw.Widget> get legalBefore {
    if (!(invoice.isVoided && !proforma)) return const <pw.Widget>[];
    return [
            pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 12),
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: pdfAccent),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
              ),
              child: PdfText(strings.voided,
                  style: pw.TextStyle(
                      fontSize: 10,
                      color: pdfAccent,
                      fontWeight: pw.FontWeight.bold)),
            )
    ];
  }

  /// What stands after the body of every design: the detail pages of a detailed
  /// invoice, its attendance and its activity.
  List<pw.Widget> get legalAfter => _sections.annex();

  /// ── Digital signature ── A proforma has none: nothing was issued, so
  /// there is nothing to fingerprint.
  List<pw.Widget> _signature() {
    if (proforma) return const <pw.Widget>[];
    return [
          pw.Container(
            padding: const pw.EdgeInsets.only(top: 6),
            decoration: const pw.BoxDecoration(
              border: pw.Border(top: pw.BorderSide(color: pdfHairline)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                PdfText(strings.signature,
                    style: const pw.TextStyle(fontSize: 7, color: pdfMuted)),
                PdfText(invoice.signature,
                    style: const pw.TextStyle(fontSize: 7, color: pdfMuted)),
              ],
            ),
          )
    ];
  }
}
