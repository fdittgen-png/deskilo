// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A letter drawn from report bands: the reminders, statements and reports.
import 'dart:typed_data';

import 'package:deskilo_document_pdf/paper_format.dart';
import 'package:deskilo_document_pdf/report_block_widgets.dart';
import 'package:deskilo_document_pdf/report_flow_page.dart';
import 'package:deskilo_document_pdf/report_watermark.dart';
import 'package:pdf/widgets.dart' as pw;

import 'credit_transfer_code_pdf.dart';
import 'invoice_report.dart';

/// A standalone banded LETTER (#472: the payment reminders) — the
/// report bands on its paper (#3852) with the page footer, but NONE of the
/// invoice's legal chrome: no signature (nothing was issued), no void
/// watermark, no annex.
class BandedLetter {
  const BandedLetter({
    required this.report,
    required this.pageLabel,
    this.reportImages = const {},
    required this.documentTitle,
    required this.baseFont,
    required this.boldFont,
    this.watermark = '',
    this.paymentCode,
  });

  final InvoiceReport report;
  final String pageLabel;
  final Map<String, Uint8List> reportImages;
  final String documentTitle;
  final pw.Font baseFont;
  final pw.Font boldFont;

  /// #917 — 'DEVELOPMENT' when the workspace is not a real one. Every
  /// report the app prints goes through here or through the positioned
  /// engine, and both carry it: a statement, an agreement, a VAT report
  /// or a reminder from a rehearsal space must be as unmistakable as
  /// the invoices are.
  final String watermark;

  /// The code a bank app pays the reminded invoice from; null prints none.
  final pw.Widget? paymentCode;

  /// The letter as a PDF, with [code] in place of [paymentCode].
  Future<Uint8List> _drawn(pw.Widget? code) {
    final doc = pw.Document(title: documentTitle, producer: 'DesKilo')
      ..addPage(
        reportFlowPage(
          pageTheme: pw.PageTheme(
            pageFormat: pdfPageFormatOf(report.paper),
            theme: pw.ThemeData.withFont(base: baseFont, bold: boldFont),
            margin: const pw.EdgeInsets.fromLTRB(48, 44, 48, 44),
            buildForeground: reportWatermarkForeground(watermark),
          ),
          documentTitle: documentTitle,
          pageLabel: pageLabel,
          firstHeader: (context) => reportBlockWidgets(report.header, images: reportImages),
          continuation: report.continuation.isEmpty ? null :
              (context) => reportBlockWidgets(report.continuation, images: reportImages),
          footer: (context) => reportBlockWidgets(report.footer, images: reportImages),
          body: (context) => bodyWithPaymentCode(report.body, code, images: reportImages),
          numberFirstPage: report.numberFirstPage,
        ),
      );
    return doc.save();
  }

  /// The letter as a PDF. The code never costs a page: a letter it would
  /// lengthen goes out without it.
  Future<Uint8List> toPdf() async {
    final coded = await _drawn(paymentCode);
    if (paymentCode == null || pdfPageCount(coded) == 1) return coded;
    final plain = await _drawn(null);
    return pdfPageCount(coded) > pdfPageCount(plain) ? plain : coded;
  }
}
