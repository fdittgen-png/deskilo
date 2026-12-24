// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A document prepared once, for the screen and for the file. Both take the same
// design, the same data and the same pictures from here, so what a person looks
// at is what the paper will say.
import 'dart:typed_data';

import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../domain/invoice_report.dart';
import '../domain/report_layout/layout_render.dart';
import 'bank_reconciliation_words.dart';
import 'design_fallbacks.dart' show reportRefusedDesign;
import 'invoice_documents.dart';
import 'printed_design.dart';
import 'report_layout_actions.dart';
import 'widgets/report_layout_preview_dialog.dart';
import 'widgets/report_preview.dart';

/// A document of the report engine, ready to be shown and to be printed.
class PreparedLetter {
  const PreparedLetter({
    required this.kind,
    required this.title,
    required this.data,
    required this.design,
    required this.report,
    required this.pageLabel,
    this.paper,
    this.images = const {},
    this.mandatoryNotices = const [],
    this.watermark = '',
  });

  /// The kind of its report, which a trace names it by.
  final String kind;

  /// What the document calls itself, and its file unless a caller names that.
  final String title;

  /// What the design is filled with.
  final Map<String, Object?> data;

  /// The design that prints it.
  final PrintedDesign design;

  /// Its bands, filled: what prints, or what stands behind a layout.
  final InvoiceReport report;

  /// The word before a page's number.
  final String pageLabel;

  /// The paper it is printed on; null leaves each design its own.
  final Paper? paper;

  /// Pictures drawn for this document alone, by the name its design gives them.
  final Map<String, Uint8List> images;

  /// What the document says whatever its design does.
  final List<String> mandatoryNotices;

  /// The word printed across every page, or ''.
  final String watermark;
}

/// The letter that prints [data] as a document of [letter]'s kind in
/// [language] ('' is the reader's): its design, its bands, its paper and its
/// marks. [pageLabel] is the reader's word unless the caller gives another.
PreparedLetter prepareLetter(
  BuildContext context,
  WidgetRef ref, {
  required PrintedLetter letter,
  required Map<String, Object?> data,
  String language = '',
  String? pageLabel,
  List<String> mandatoryNotices = const [],
}) => PreparedLetter(
  kind: letter.kind,
  title: letter.title,
  data: data,
  design: workspaceDesignOf(ref, letter.kind,
      language: language, l10n: language.isEmpty ? context.l10n : l10nForLanguage(language)),
  report: renderLetterDoc(context, ref, docId: letter.kind, data: data, language: language),
  pageLabel: pageLabel ?? context.l10n.invoicePdfPage,
  paper: kindPaperOf(ref, letter.kind),
  mandatoryNotices: mandatoryNotices,
  watermark: developmentMark(context, ref),
);

/// The file of [letter], under [fileName] or else its title.
Future<({Uint8List bytes, String fileName})> preparedLetterPdf(
  WidgetRef ref,
  PreparedLetter letter, {
  String? fileName,
}) async {
  final design = letter.design;
  final pdf = await letterPdfOf(
    ref,
    (
      report: letter.report,
      title: letter.title,
      layoutXml: design is LayoutDesign ? design : null,
      data: letter.data,
      images: letter.images,
    ),
    kind: letter.kind,
    pageLabel: letter.pageLabel,
    mandatoryNotices: letter.mandatoryNotices,
    watermark: letter.watermark,
  );
  return (bytes: pdf.bytes, fileName: fileName ?? pdf.fileName);
}

/// Shows [letter] as it will print: its layout, or its bands. [simulated] says
/// that it holds sample data, [named] names the document, and [annexes] follow
/// it on sheets of their own, which only bands have.
Future<void> showPreparedLetter(
  BuildContext context,
  WidgetRef ref,
  PreparedLetter letter, {
  bool simulated = false,
  PreviewName? named,
  List<QuickPreviewAnnex> annexes = const [],
}) async {
  final design = letter.design;
  if (design is LayoutDesign && _canBeFilled(design, letter)) {
    return showLayoutQuickPreview(
      context,
      ref,
      layoutXml: design.xml,
      data: letter.data,
      paper: letter.paper,
      simulated: simulated,
      named: named,
      details: (images: letter.images, notices: letter.mandatoryNotices, pageLabel: letter.pageLabel),
    );
  }
  final bands = withBankReconciliationNotices(letter.report, letter.mandatoryNotices)
      .onPaper(letter.paper ?? letter.report.paper);
  final images = await resolveReportImages(ref, bands, prepared: letter.images);
  if (!context.mounted) return;
  await showReportQuickPreview(context,
      report: bands, simulated: simulated, images: images, annexes: annexes, named: named);
}

/// Whether [design] can be filled with what [letter] says. One that cannot is
/// traced and reported as the file does it, which prints the bands then too.
bool _canBeFilled(LayoutDesign design, PreparedLetter letter) {
  try {
    renderLayoutDocument(design.xml, letter.data);
    return true;
  } on LayoutException catch (e, st) {
    traceRefusedDesign('report layout for ${letter.kind}', e, st, instead: 'showing the bands');
    reportRefusedDesign(design);
    return false;
  }
}
