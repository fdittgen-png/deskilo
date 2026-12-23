// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — the PDF side of the invoice actions: save, download, share, quick
// view and the regrouped-annex question they share. Split out of
// invoice_actions.dart (was invoice_actions_part1); same functions, same
// behaviour.
import 'dart:async';
import 'dart:typed_data';

import 'package:deskilo_document_model/paper.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/share/file_sharer.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../../core/ui/print_or_retry.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/invoice_report.dart';
import '../domain/report_data.dart';
import '../domain/report_data_balance.dart';
import '../providers/money_providers.dart';
import 'invoice_actions.dart' show requireWorkspaceTaxReference, workspaceTaxReference;
import 'invoice_document_locale.dart';
import 'invoice_documents.dart';
import 'invoice_original_document.dart';
import 'period_label.dart';
import 'report_defaults.dart';
import 'report_facts_of.dart';
import 'report_layout_actions.dart';
import 'sent_invoice.dart';
import 'widgets/report_preview.dart';

/// #837 — the invoices [invoice] regrouped, resolved from the archive in
/// the order its own snapshot lists them. Empty when it regroups
/// nothing, or when the archive has not loaded them.
List<Invoice> _regroupedSourcesOf(WidgetRef ref, Invoice invoice) {
  if (invoice.settles.isEmpty) return const [];
  // #3680 — never an empty list for an archive that did not answer.
  final all = ref.read(invoicesProvider).requireValue;
  return [
    for (final source in invoice.settles)
      ...all.where((i) => i.id == source.invoiceId),
  ];
}

/// #837 — a regrouping invoice goes out either on its own or with the
/// invoices it replaced appended behind it, each stamped with where its
/// balance went. Asked at export time rather than settled once in a
/// setting, because the answer depends on who receives the document: a
/// member wants the detail, an accountant already has the originals.
///
/// Returns the invoices to append, empty for "this one alone", and null
/// when the question was dismissed — nothing should be exported then.
Future<List<Invoice>?> askRegroupedAnnexes(
  BuildContext context,
  WidgetRef ref,
  Invoice invoice,
) async {
  final sources = _regroupedSourcesOf(ref, invoice);
  if (sources.isEmpty) return const [];
  final l10n = context.l10n;
  final include = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        l10n.settlementAnnexTitle,
      ),
      content: Text(
        l10n.settlementAnnexBody(sources.length),
      ),
      actions: [
        TextButton(
          key: const ValueKey('invoice-annex-alone'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.settlementAnnexAlone),
        ),
        FilledButton(
          key: const ValueKey('invoice-annex-with'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.settlementAnnexWith),
        ),
      ],
    ),
  );
  if (include == null) return null;
  return include ? sources : const [];
}


/// Delivers [bytes] as [fileName] the way this platform can be truthful
/// about — Downloads, the browser's download, an iPhone's Export… choice —
/// and tells the person what actually happened: the shared "download,
/// don't just share" path of every money document (#474). A browser
/// request offers "Download again", the user gesture a blocked hand-over
/// needs. Answers whether the file was handed out ([fileHandedOut]).
Future<bool> savePdfToDownloads(
  BuildContext context,
  WidgetRef ref, {
  required Uint8List bytes,
  required String fileName,
}) async {
  final delivery =
      await deliverFile(context, ref, bytes: bytes, fileName: fileName);
  if (!context.mounted) return fileHandedOut(delivery);
  announceFileDelivery(
    context,
    delivery,
    retry: () => unawaited(
      savePdfToDownloads(context, ref, bytes: bytes, fileName: fileName),
    ),
  );
  return fileHandedOut(delivery);
}


/// #3673 — what share, download and the invoice e-mail print an invoice
/// with: one set of options for one builder, in the invoice's own document
/// language (#3850).
InvoicePdfFileOptions invoiceShareOptions(
  BuildContext context,
  WidgetRef ref,
  Invoice invoice,
  List<Invoice> annexes, {
  bool copy = false,
}) => InvoicePdfFileOptions(
  reference: requireWorkspaceTaxReference(ref),
  // #920 — through layoutImage, so the shipped layouts' `logo`
  // resolves to whatever the owner actually called theirs.
  reportImage: (String name) => layoutImage(ref, name),
  memberTerms: memberTermsFor(ref, invoice.memberId),
  people: invoicePrintPeopleOf(ref, invoice),
  dueAt: invoiceDueAt(ref, invoice),
  copy: copy || rendersCopy(ref),
  settledIn: settledStampOf(
    context,
    ref,
    invoice,
    l10n: l10nForLanguage(invoiceDocumentLocale(ref, invoice).language),
  ),
  annexInvoices: annexes,
  template: invoicePdfTemplateFor(ref),
  workspace: ref.read(currentWorkspaceProvider).value,
  // #4892 — a copy says what is still owed.
  balance: invoiceBalanceFor(ref, invoice),
);

Future<void> downloadInvoicePdf(
  BuildContext context,
  WidgetRef ref,
  Invoice shown,
) =>
    printOrRetry(context, 'downloadInvoicePdf', () async {
      await readDocumentPolicies(ref);
      if (!context.mounted) return;
    final invoice = await SentInvoice(context, ref).of(shown);
    if (invoice == null || !context.mounted) return;
    final l10n = context.l10n;
    final annexes = await askRegroupedAnnexes(context, ref, invoice);
    if (annexes == null || !context.mounted) return;
    await runGuarded(
      context,
      domain: 'money',
      message: 'invoice download failed',
      errorText:
          l10n.workspaceGenericError,
      action: () async {
        final pdf = await InvoiceDocumentFlow(context, ref).fileFor(invoice, annexes);
        if (!context.mounted) return;
        await savePdfToDownloads(
          context,
          ref,
          bytes: Uint8List.fromList(pdf.bytes),
          fileName: pdf.fileName,
        );
      },
    );
    }, refresh: () => ref.invalidate(invoicesProvider));


/// #514 — see the rendered invoice ON SCREEN before any PDF exists.
/// Renders through the workspace template; an uncustomized template
/// falls back to the default bands so the quick view always works.
Future<void> quickViewInvoice(
  BuildContext context,
  WidgetRef ref,
  Invoice shown, {
  bool proforma = false,
}) =>
    printOrRetry(context, 'quickViewInvoice', () async {
      await readDocumentPolicies(ref);
      if (!context.mounted) return;
    // a proforma is no invoice of the archive: what is shown is all there is
    final invoice = proforma ? shown : await SentInvoice(context, ref).of(shown);
    if (invoice == null || !context.mounted) return;
    final l10n = context.l10n;
    final reference = workspaceTaxReference(ref);
    if (reference == null) {
      AppSnack.error(context, l10n.workspaceTaxContextNotReady);
      return;
    }
    final annexes = await askRegroupedAnnexes(context, ref, invoice);
    if (annexes == null || !context.mounted) return;
    // #3850 — the document's own language and conventions, as it prints.
    final locale = invoiceDocumentLocale(ref, invoice);
    final words = l10nForLanguage(locale.language);
    final template = invoicePdfTemplateFor(ref).forLocale(locale.language);
    final data = withOwnerTexts({
      ...invoiceReportData(
        documentStringsOf(locale),
        invoice,
        memberTerms: memberTermsFor(ref, invoice.memberId),
        proforma: proforma,
        copy: rendersCopy(ref),
        workspace: ref.read(currentWorkspaceProvider).value,
        reference: reference,
        // #5220 -- the due date the PDF prints, so the preview states the same deadline
        dueAt: invoiceDueAt(ref, invoice),
      ),
      ...invoicePrintPeopleOf(ref, invoice).data,
      // #4892 — what is still owed, as the PDF prints it; a proforma owes its total.
      if (!proforma)
        ...invoiceBalanceData(documentStringsOf(locale), invoice.currency,
            invoiceBalanceFor(ref, invoice)),
    }, template.texts);
    var bands = proforma
        ? (template.proformaBands ?? template.invoiceBands)
        : template.invoiceBands;
    if (!bands.hasBands) bands = defaultBandsForDoc('invoice', words);
    // #4119 -- the sheet is the paper the invoice froze at issue.
    final paper = Paper.fromWire(invoice.paper) ?? Paper.a4;
    final report = renderReportBands(bands: bands, data: data)?.onPaper(paper);
    if (report == null) {
      AppSnack.error(
        context,
        l10n.workspaceGenericError,
      );
      return;
    }
    // #837 — the regrouped invoices as further sheets, same stamp as the
    // PDF, each below the one before it.
    final stamp = words.invoicePdfSettledIn(invoice.number);
    final annexReports = <QuickPreviewAnnex>[];
    for (final source in annexes) {
      final sourceReport = renderReportBands(
        bands: bands,
        data: withOwnerTexts(
          {...invoiceReportData(
            documentStringsOf(locale),
            source,
            memberTerms: memberTermsFor(ref, source.memberId),
            proforma: false,
            copy: rendersCopy(ref),
            workspace: ref.read(currentWorkspaceProvider).value,
            reference: reference,
            dueAt: invoiceDueAt(ref, source),
          ), ...invoicePrintPeopleOf(ref, source).data},
          template.texts,
        ),
      );
      if (sourceReport != null) {
        annexReports.add((report: sourceReport.onPaper(paper), stamp: stamp));
      }
    }
    final images = await resolveReportImages(ref, report);
    if (!context.mounted) return;
    // #3853 — what an invoice that keeps its original shows is a preview
    final keeps = invoice.keepsOriginal && !proforma;
    await showReportQuickPreview(context, annexes: annexReports, report: report,
      simulated: false, images: images,
      named: _quickViewNamed(context, ref, invoice, keeps: keeps));
    }, refresh: () => ref.invalidate(invoicesProvider));


/// #5221 -- the quick view names the invoice chosen, by its number and its period: never "your newest". #3853 -- an
/// invoice that keeps its original says the view is a preview and offers the original.
({String title, VoidCallback? download}) _quickViewNamed(
  BuildContext context,
  WidgetRef ref,
  Invoice invoice, {
  required bool keeps,
}) {
  final l10n = context.l10n;
  if (keeps) return (title: l10n.invoiceQuickViewIsPreview, download: () => downloadInvoicePdf(context, ref, invoice));
  final period = invoicePeriodLabel(context, invoice);
  return (
    title: invoice.number.isEmpty
        ? l10n.reportPreviewOfPeriod(period)
        : l10n.reportPreviewOfInvoice(invoice.number, period),
    download: null,
  );
}

Future<void> shareInvoicePdf(
  BuildContext context,
  WidgetRef ref,
  Invoice shown,
) =>
    printOrRetry(context, 'shareInvoicePdf', () async {
      await readDocumentPolicies(ref);
      if (!context.mounted) return;
    final invoice = await SentInvoice(context, ref).of(shown);
    if (invoice == null || !context.mounted) return;
    final l10n = context.l10n;
    final annexes = await askRegroupedAnnexes(context, ref, invoice);
    if (annexes == null || !context.mounted) return;
    await runGuarded(
      context,
      domain: 'money',
      message: 'invoice share failed',
      errorText:
          l10n.workspaceGenericError,
      action: () async {
        final pdf = await InvoiceDocumentFlow(context, ref).fileFor(invoice, annexes);
        await ref.read(fileSharerProvider)(
          bytes: Uint8List.fromList(pdf.bytes),
          fileName: pdf.fileName,
          mimeType: 'application/pdf',
        );
      },
    );
    }, refresh: () => ref.invalidate(invoicesProvider));
