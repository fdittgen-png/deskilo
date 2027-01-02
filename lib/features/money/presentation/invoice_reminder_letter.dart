// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #472 / #3587 -- the reminder LETTER of an invoice: rendered once
// ([reminderLetterReport]) and read by two surfaces -- the PDF that is shared
// ([buildReminderPdfFile]) and the on-screen preview of the by-hand queue.
// Moved unchanged out of invoice_documents.dart, which it took under its
// length budget.
import 'dart:typed_data';

import 'package:deskilo_document_pdf/named_drawing.dart' show NamedDrawing;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/state/policy_read.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/invoice_pdf.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/invoice_report.dart';
import '../domain/report_data_letters.dart';
import '../providers/money_providers.dart';
import 'business_shown.dart';
import 'design_fallbacks.dart' show designFallbacks, reportRefusedDesign;
import 'document_pictures.dart';
import 'invoice_document_locale.dart';
import 'invoice_documents.dart'
    show
        developmentMark,
        invoiceDocumentLocale,
        invoicePdfTemplateFor,
        resolveMemberReportLanguage;
import 'invoice_payment_code.dart';
import 'letter_words.dart';
import 'paper_file_name.dart';
import 'printed_design.dart';
import 'report_facts_of.dart';
import 'report_layout_actions.dart';

/// The document language of [invoice]'s customer (#496): their preference
/// → the business's document language → its country's (#3850). The reminder
/// letter resolves it here.
Future<String> customerDocumentLanguage(WidgetRef ref, Invoice invoice) async {
  // #3680 — the language comes from the members as read; a read that did
  // not answer fails the document instead of choosing a language blindly.
  // #3742 — awaited: a read still running is not a failure.
  final members = await ref.read(workspaceMembersProvider.future);
  final member = members.withJoined.where((m) => m.id == invoice.memberId).firstOrNull;
  final userId = member?.userId;
  final profile = userId == null
      ? null
      : ref.read(memberProfilesProvider).value?[userId];
  return resolveMemberReportLanguage(
    ref,
    memberLocale:
        member?.preferredLocaleOverride ?? profile?.preferredLocale ?? '',
  );
}

/// The reminder letter of [invoice] at [level], rendered (#472): the owner's
/// band set for that level, else the shipped localized default, in the
/// language of the invoice it reminds of (#3850). A broken custom band set
/// falls back to the default: a reminder must never fail on a template.
/// [language] is that language: the e-mail's text is written in it too.
///
/// The `design` is what prints it on paper; with a layout there, the report is
/// the bands behind it, and `data` is what the layout prints. An own band set
/// that does not render is reported to the person when it is what prints. The
/// designer gives its unsaved [draft], which stands for the saved design.
Future<({
  InvoiceReport report,
  PrintedDesign design,
  Map<String, Object?> data,
  String title,
  AppLocalizations l10n,
  String language,
})>
reminderLetterReport(
  WidgetRef ref,
  BuildContext context,
  Invoice invoice, {
  required int level,
  required TaxReferenceSet reference,
  InvoicePdfTemplate? draft,
}) async {
  // #3850 — a reminder follows the invoice it reminds of: its frozen
  // language and conventions (a legacy invoice: the business's), so the
  // jurisdiction's rule (French in Quebec) holds for its reminders too.
  final locale = invoiceDocumentLocale(ref, invoice);
  final language = locale.language;
  final l10n = await l10nForLanguage(language);
  // the days between two reminders are the customer's new time to pay: no letter names a deadline from rules not read yet
  if (!ref.read(dunningRulesProvider).hasValue) await readPolicy(ref, dunningRulesProvider, dunningRulesProvider.future);
  // No reminder is made without its page, or on another business's paper.
  stopUnlessShown(ref, invoice.workspaceId);
  final title = _reminderTitle(l10n, level);
  final data = reminderReportData(
    documentStringsIn(l10n, locale),
    reminderFactsOf(ref, invoice),
    invoice,
    level: level,
    reference: reference,
  );
  final template = (draft ?? invoicePdfTemplateFor(ref)).forLocale(language);
  final design = workspaceDesignOf(ref, 'r$level', language: language, l10n: l10n, draft: draft);
  final BandDesign(:bands, :own, shipped: shippedBands) = design.onBands;
  final texted = withOwnerTexts(data, template.texts);
  InvoiceReport shipped() => renderReportBands(bands: shippedBands, data: texted)!;
  final printed = own ? renderReportBands(bands: bands, data: texted)?.backedBy(shipped) : null;
  if (own && printed == null && design is BandDesign) designFallbacks.add();
  final report = printed ?? shipped();
  // #4119 -- a reminder is a letter written today, on the business's paper:
  // the sheet the preview draws is the one the PDF prints.
  return (
    report: report.onPaper(
      kindPaperOf(ref, 'r$level', reminderLevels: level),
    ),
    design: design,
    data: texted,
    title: title,
    l10n: l10n,
    language: language,
  );
}

/// What the reminder of [level] is called in [words].
String _reminderTitle(AppLocalizations words, int level) =>
    level <= 1 ? words.reminderPdfTitleFriendly : words.reminderPdfTitleLevel(level);

/// The file of the reminder LETTER for [invoice] at [level] (#472), printed by
/// the design [printedDesignOf] answers: a layout with the payment code where
/// it has a place for it, or bands. A design that is refused, or bands taller
/// than a page, give way to the ones behind: a reminder must never fail on a
/// template. The [draft] of the designer stands for the design the business saved.
Future<({List<int> bytes, String fileName, String title, String language})>
buildReminderPdfFile(
  BuildContext context,
  WidgetRef ref,
  Invoice invoice, {
  required int level,
  required TaxReferenceSet reference,
  InvoicePdfTemplate? draft,
}) async {
  // Read before any await: the context is not used across a gap.
  final pictures = DocumentPictures(ref, of: invoice.workspaceId);
  final mark = developmentMark(context, ref);
  final code = paymentCodeOf(invoice, owedNow(ref, invoice), ref.read(currentWorkspaceProvider).value);
  final formatLocale = invoiceDocumentLocale(ref, invoice).formatLocale;
  final letter = await reminderLetterReport(
    ref,
    context,
    invoice,
    level: level,
    reference: reference,
    draft: draft,
  );
  final (:title, :l10n, :design, :data, :report, language: _) = letter;
  final kind = 'r$level';
  final documentTitle = '$title ${invoice.number}';
  final pageLabel = l10n.invoicePdfPage;
  final paymentCode = printedPaymentCode(code, invoice.currency, l10n, formatLocale);
  // #3852 — a reminder is a letter written today: the business's paper.
  final paper = kindPaperOf(ref, kind, reminderLevels: level);
  Future<pw.Font> font(String asset) async =>
      pw.Font.ttf(await rootBundle.load(asset));
  Uint8List? laidOut;
  if (design is LayoutDesign) {
    Future<Uint8List?> drawn(pw.Widget? code) => tryLayoutPdf(
      layoutXml: design.xml,
      data: {...data, if (code != null) paymentCodeName: true},
      what: kind,
      print: LayoutPrint(
        documentTitle: documentTitle,
        pageLabel: pageLabel,
        watermark: mark,
        additionalBody: [if (code != null) NamedDrawing(paymentCodeName, code)],
        paper: paper,
      ),
      font: font,
      image: pictures.named,
    );
    laidOut = await drawn(paymentCode);
    // The code never costs a page: a letter it would lengthen goes out without it.
    if (paymentCode != null && laidOut != null && pdfPageCount(laidOut) > 1) {
      final plain = await drawn(null);
      if (plain != null && pdfPageCount(laidOut) > pdfPageCount(plain)) laidOut = plain;
    }
    if (laidOut == null) reportRefusedDesign(design);
  }
  final bytes = laidOut ?? await printReportBands<Uint8List>(report, kind: kind, print: (report) async => BandedLetter(
    report: report,
    reportImages: await pictures.inBands(report),
    paymentCode: paymentCode,
    pageLabel: pageLabel,
    documentTitle: documentTitle,
    baseFont: await font('assets/fonts/Roboto-Regular.ttf'),
    boldFont: await font('assets/fonts/Roboto-Bold.ttf'),
    watermark: mark,
  ).toPdf());
  final fileName = await businessPaperFileName(
    ref,
    (words) => '${_reminderTitle(words, level)} ${invoice.number}',
    customer: invoice.clientName,
    day: paperNowOf(ref),
  );
  // What answers is mailed, shared and counted as a reminder at once.
  stopUnlessShown(ref, invoice.workspaceId);
  return (
    bytes: bytes,
    fileName: fileName,
    title: title,
    language: letter.language,
  );
}
