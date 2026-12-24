// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #494 / #875 — a letter document's PDF: its positioned layout when it
// has one that renders, else its bands.
//
// #2898 — a document may bring pictures drawn for it alone (the
// configuration PDF's level plans). They go by the names its markup
// gives them, win over the workspace's image library and are never
// fetched from it. invoice_documents.dart re-exports this file.
import 'dart:typed_data';

import 'package:deskilo_document_pdf/pdf_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/files/file_names.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../domain/invoice_pdf.dart';
import '../domain/invoice_report.dart';
import '../domain/report_kind.dart';
import 'design_fallbacks.dart' show reportRefusedDesign;
import 'invoice_documents.dart' show developmentMark;
import 'printed_design.dart';
import 'report_image_resolve.dart';
import 'report_layout_actions.dart';

/// #3852 — what a letter is: its report [kind], which decides the paper it
/// is printed on, and its [title].
class PrintedLetter {
  const PrintedLetter({required this.kind, required this.title, this.mandatoryNotices = const []});

  final String kind;
  final String title;

  /// What it says whatever its design does.
  final List<String> mandatoryNotices;
}

/// The PDF of a rendered letter document (#494).
///
/// #875 — with [layoutXml] and [data] the positioned engine renders the
/// letter and [report] is only the fallback for a layout that fails.
Future<({Uint8List bytes, String fileName})> letterDocPdf(
  BuildContext context,
  WidgetRef ref, {
  required InvoiceReport report,
  required PrintedLetter letter,
  LayoutDesign? layoutXml,
  Map<String, Object?> data = const {},
}) => letterPdfOf(
  ref,
  (
    report: report,
    title: letter.title,
    layoutXml: layoutXml,
    data: data,
    images: const {},
  ),
  kind: letter.kind,
  mandatoryNotices: letter.mandatoryNotices,
  // #917 — read before the first await: the context must not be used
  // across an async gap, and the answer cannot change mid-render.
  pageLabel: context.l10n.invoicePdfPage,
  watermark: developmentMark(context, ref),
);

/// [letterDocPdf] with its words resolved: the [pageLabel], and the
/// [watermark] a development workspace prints (#917). #2898 — the
/// source's `images` are the document's own pictures, by the name its
/// markup gives them, in the positioned layout and the bands alike.
/// #3852 — both engines print it on the business's paper when its [kind]
/// declares that paper, else on its design's own. An own layout that is
/// refused is reported to the person, and the bands are printed; own bands
/// taller than a page give way to the shipped ones ([printReportBands]).
Future<({Uint8List bytes, String fileName})> letterPdfOf(
  WidgetRef ref,
  ({
    InvoiceReport report,
    String title,
    LayoutDesign? layoutXml,
    Map<String, Object?> data,
    Map<String, Uint8List> images,
  })
  source, {
  required String kind,
  required String pageLabel,
  List<String> mandatoryNotices = const [],
  String watermark = '',
}) async {
  final (:report, :title, :layoutXml, :data, :images) = source;
  final printed = reportKindById(kind);
  final paper = printed?.printedOn(businessPaperOf(ref));
  Future<pw.Font> font(String asset) async =>
      pw.Font.ttf(await rootBundle.load(asset));
  if (layoutXml != null) {
    final bytes = await tryLayoutPdf(
      layoutXml: layoutXml.xml,
      data: data,
      what: kind,
      print: LayoutPrint(
        documentTitle: title,
        pageLabel: pageLabel,
        // #917 — a report from a rehearsal space says so, like its
        // invoices do.
        watermark: watermark,
        numberFirstPage: printed?.numbersFirstPage ?? false,
        paper: paper,
        additionalBody: [
          for (final notice in mandatoryNotices)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: AppSpacing.sm),
              child: PdfText(notice),
            ),
        ],
      ),
      font: font,
      image: (name) async => images[name] ?? await layoutImage(ref, name),
    );
    if (bytes != null) {
      return (bytes: bytes, fileName: '${safeFileSlug(title)}.pdf');
    }
    reportRefusedDesign(layoutXml);
  }
  final bytes = await printReportBands(report, kind: kind, print: (report) async => buildBandedLetterPdf(
    report: InvoiceReport(
      header: report.header,
      body: [
        ...report.body,
        for (final notice in mandatoryNotices) ReportText(notice),
      ],
      footer: report.footer,
      continuation: report.continuation,
      numberFirstPage: report.numberFirstPage,
      paper: paper ?? report.paper,
    ),
    reportImages: await resolveReportImages(
      ref,
      report,
      strict: true,
      prepared: images,
    ),
    pageLabel: pageLabel,
    documentTitle: title,
    baseFont: await font('assets/fonts/Roboto-Regular.ttf'),
    boldFont: await font('assets/fonts/Roboto-Bold.ttf'),
    watermark: watermark,
  ));
  return (
    bytes: Uint8List.fromList(bytes),
    fileName: '${safeFileSlug(title)}.pdf',
  );
}
