// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3853 — the screens' side of an issued invoice's stored original: how it
// is rendered, handed over, and kept right after issue. Which bytes are the
// document is decided by InvoiceOriginals (application/invoice_originals).
//
// The original is the invoice alone, in its frozen language, format and
// paper, without a copy stamp, a paid stamp or appended sources: the
// Factur-X PDF/A-3 where the business's country has an e-invoice route,
// else the plain PDF with its CII recorded beside it.
import 'dart:async';
import 'dart:typed_data';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/failure/action_stopped.dart';
import '../../../core/files/file_names.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/invoice_originals.dart';
import '../application/originals_summary.dart';
import '../domain/e_invoice_routing.dart';
import '../providers/guest_pass_providers.dart' show currentWorkspaceProvider;
import '../providers/invoice_original_providers.dart';
import '../providers/money_providers.dart';
import 'business_shown.dart';
import 'document_pictures.dart';
import 'e_invoice_identity.dart';
import 'invoice_actions.dart' show requireWorkspaceTaxReference;
import 'invoice_documents.dart';
import 'invoice_factur_x_xml.dart';
import 'invoice_pdf_actions.dart' show invoiceShareOptions, savePdfToDownloads;
import 'paper_file_name.dart';
import 'report_facts_of.dart';
import 'sent_invoice.dart';
import 'widgets/report_image_picker.dart' show showReportImagePicker;

/// An invoice's document as a screen hands it over, from [context] and [ref].
class InvoiceDocumentFlow {
  const InvoiceDocumentFlow(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  /// The document of [invoice]: its stored original, or a copy that says why
  /// it is one.
  Future<InvoiceDocument> documentOf(Invoice invoice) => ref
      .read(invoiceOriginalsProvider)
      .documentOf(invoice, ({required copy}) => _render(invoice, copy: copy));

  /// The file a download or a share hands over: the invoice's document, or,
  /// with [annexes], the bundle with its regrouped sources, stamped as a copy
  /// and never the original. A copy says why it is one.
  Future<({List<int> bytes, String fileName})> fileFor(
    Invoice invoice,
    List<Invoice> annexes,
  ) async {
    if (annexes.isNotEmpty) {
      final words = await invoiceWordsOf(ref, invoice);
      stopUnlessShown(ref, invoice.workspaceId);
      if (!context.mounted) return (bytes: const <int>[], fileName: '');
      final bundle = await buildInvoicePdfFile(
        context,
        invoice,
        invoiceShareOptions(context, ref, invoice, annexes, words: words, copy: true),
      );
      final name = await invoiceFileName(ref, invoice);
      stopUnlessShown(ref, invoice.workspaceId);
      return (bytes: bundle.bytes, fileName: name);
    }
    final document = await documentOf(invoice);
    final name = await invoiceFileName(ref, invoice);
    stopUnlessShown(ref, invoice.workspaceId);
    final why = _whyACopy(document);
    if (why != null && context.mounted) {
      final l10n = context.l10n;
      AppSnack.info(
        context,
        why(l10n),
        // #3984 — an original refused for its weight: the picture library
        // is where the heavy pictures are found and brought to print size.
        action: document.source == InvoiceDocumentSource.tooLarge
            ? SnackBarAction(
                key: const ValueKey('invoice-original-open-picture-library'),
                label: l10n.reportImagesOpenLibrary,
                onPressed: () => unawaited(showReportImagePicker(context, ref)),
              )
            : null,
      );
    }
    return (bytes: document.bytes, fileName: name);
  }

  /// The Factur-X of [invoice] as it leaves for a platform or a download:
  /// its stored original, made first if it is missing, which is the
  /// Factur-X wherever the business's country has an e-invoice route. Null
  /// when the invoice has no original: the caller renders it as before.
  Future<({List<int> bytes, String fileName})?> facturXOriginal(
    Invoice invoice,
  ) async {
    final document = await documentOf(invoice);
    if (document.source != InvoiceDocumentSource.original) return null;
    return (
      bytes: document.bytes,
      fileName: '${safeFileSlug('facturx ${invoice.number}')}.pdf',
    );
  }

  /// The Factur-X file of [invoice]: its stored original where it has one,
  /// else rendered now as before, for the [seller], [buyer] and [iban] given.
  Future<({List<int> bytes, String fileName})> facturXFile(
    Invoice invoice, {
    required InvoiceParty seller,
    required InvoiceParty buyer,
    required String iban,
  }) async {
    final original = await facturXOriginal(invoice);
    stopUnlessShown(ref, invoice.workspaceId);
    if (original != null) return original;
    if (!context.mounted) return (bytes: const <int>[], fileName: '');
    return buildFacturXFile(
      context,
      ref,
      invoice,
      seller: seller,
      buyer: buyer,
      iban: iban,
    );
  }

  /// #4120 — the voucher an archive or an export files for [invoice]: its
  /// stored original, with the CII stored beside it ([FiledVoucher.xml], null
  /// when it no longer matches its digest), or, where it has none, the
  /// Factur-X rendered now for the [seller], [buyer] and [iban] given, with
  /// where its bytes came from and why, for the summary that names it.
  Future<FiledVoucher> voucherOf(
    Invoice invoice, {
    required InvoiceParty seller,
    required InvoiceParty buyer,
    required String iban,
  }) async {
    // Asked for each invoice of a loop that files several.
    stopUnlessShown(ref, invoice.workspaceId);
    final document = await documentOf(invoice);
    stopUnlessShown(ref, invoice.workspaceId);
    if (document.source == InvoiceDocumentSource.original) {
      final xml = await ref.read(invoiceOriginalsProvider).storedXmlOf(invoice);
      stopUnlessShown(ref, invoice.workspaceId);
      return (
        bytes: document.bytes,
        fileName: '${safeFileSlug('facturx ${invoice.number}')}.pdf',
        source: document.source,
        why: '',
        xml: xml,
      );
    }
    if (!context.mounted) {
      return (bytes: const <int>[], fileName: '', source: document.source, why: '', xml: null);
    }
    final file = await buildFacturXFile(
      context,
      ref,
      invoice,
      seller: seller,
      buyer: buyer,
      iban: iban,
    );
    return (
      bytes: file.bytes,
      fileName: file.fileName,
      source: document.source,
      why: document.why,
      xml: null,
    );
  }

  /// Keeps the originals of the invoices just issued, in turn, in the same
  /// flow and without a tap. An invoice whose original is not kept now stays
  /// issued and is kept later; how many is said in words.
  ///
  /// [askedFor]: the person asked for it (the To do's action), so a dialog
  /// shows the progress and an original not kept is said to be one that
  /// could not be kept.
  Future<void> keep(
    Iterable<String> invoiceIds, {
    bool askedFor = false,
  }) async {
    final ids = invoiceIds.toSet();
    if (ids.isEmpty) return;
    // Only ids are given: the business of the invoices is the one shown as the run begins.
    String? business;
    var kept = 0;
    final done = ValueNotifier<int>(0);
    // The progress is closed by the run that opened it, on the navigator it
    // was opened on, and only while it is still open: a page that left the
    // tree meanwhile must not leave it up, and a run that ends must never
    // close the page under it.
    final navigator = Navigator.of(context, rootNavigator: true);
    var progressOpen = askedFor;
    if (askedFor) {
      unawaited(
        _showProgress(
          done,
          ids.length,
        ).whenComplete(() => progressOpen = false),
      );
    }
    void closeProgress() {
      if (progressOpen && navigator.mounted) navigator.pop();
      progressOpen = false;
    }

    try {
      business = (await ref.read(currentWorkspaceProvider.future))?.id ?? '';
      await readDocumentPolicies(ref);
      // the list as it stands now, with the invoices just issued in it
      ref.invalidate(invoicesProvider);
      stopUnlessShown(ref, business);
      final invoices = await ref.read(invoicesProvider.future);
      for (final invoice in invoices.where((i) => ids.contains(i.id))) {
        if (!showsBusiness(ref, invoice.workspaceId)) break;
        // one that is not kept never stops the others
        try {
          final document = await documentOf(invoice);
          if (document.source == InvoiceDocumentSource.original) kept++;
          done.value++;
        } on ActionStopped {
          rethrow;
        } on Object catch (e, st) {
          done.value++;
          TraceLogger.instance.warn(
            'money',
            'the original of ${invoice.number} was not kept',
            error: e,
            stackTrace: st,
          );
        }
      }
    } on ActionStopped catch (e, st) {
      TraceLogger.instance.log(TraceLevel.info, 'money', 'keeping the originals stopped', error: e, stackTrace: st);
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'the invoices just issued could not be read to keep their originals',
        error: e,
        stackTrace: st,
      );
    }
    closeProgress();
    // The person has gone on: nothing is counted to somebody in another business.
    if (!context.mounted || (business != null && !showsBusiness(ref, business))) return;
    final l10n = context.l10n;
    final notKept = ids.length - kept;
    AppSnack.info(
      context,
      notKept == 0
          ? l10n.invoiceOriginalsKeptNow(kept)
          : askedFor
          ? l10n.invoiceOriginalsCouldNotKeep(notKept)
          : l10n.invoiceOriginalsNotKeptNow(notKept),
    );
  }

  /// The progress of a run the person asked for: done of [total].
  Future<void> _showProgress(ValueNotifier<int> done, int total) =>
      showAppDialog<void>(
        context: context,
        barrierDismissible: false,
        // Back and Escape do not close it: the run does, when it ends.
        builder: (context) => PopScope(
          canPop: false,
          child: AlertDialog(
            key: const ValueKey('invoice-originals-keeping'),
            content: ValueListenableBuilder<int>(
              valueListenable: done,
              builder: (context, value, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(context.l10n.invoiceOriginalsKeeping(value, total)),
                  const SizedBox(height: AppSpacing.md),
                  LinearProgressIndicator(
                    value: total == 0 ? null : value / total,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  /// Today's copy of [invoice] with its payment status: rendered now, stamped
  /// as a copy and with the paid stamp, saved for the person who asks. It is
  /// never stored or sent as the original.
  Future<void> copyWithPaymentStatus(Invoice shown) async {
    await readDocumentPolicies(ref);
    if (!context.mounted) return;
    final invoice = await SentInvoice(context, ref).of(shown);
    if (invoice == null || !context.mounted) return;
    final words = await wordsForThisBusiness(ref,
      invoiceDocumentLocale(ref, invoice).language,
      of: invoice.workspaceId,
    );
    if (words == null || !context.mounted) return;
    final made = await buildInvoicePdfFile(
      context,
      invoice,
      invoiceShareOptions(context, ref, invoice, const [], words: words, copy: true),
    );
    if (!context.mounted || !showsBusiness(ref, invoice.workspaceId)) return;
    await savePdfToDownloads(
      context,
      ref,
      bytes: Uint8List.fromList(made.bytes),
      fileName: made.fileName,
    );
  }

  /// The invoice alone, rendered now from its frozen language, format and
  /// paper: as a [copy], or as the original with the CII it carries. What it
  /// answers is stored for good, so it stops, and answers nothing, once
  /// another business is shown than the invoice's.
  Future<InvoiceRendered> _render(Invoice invoice, {required bool copy}) async {
    stopUnlessShown(ref, invoice.workspaceId);
    final reference = requireWorkspaceTaxReference(ref);
    final workspace = await ref.read(currentWorkspaceProvider.future);
    stopUnlessShown(ref, invoice.workspaceId);
    // Read together, before the waits for the language and the profile: the person may change the business meanwhile.
    final memberTerms = memberTermsFor(ref, invoice.memberId);
    final people = invoicePrintPeopleOf(ref, invoice);
    final dueAt = invoiceDueAt(ref, invoice);
    final template = invoicePdfTemplateFor(ref);
    // #4892 — a copy says what is still owed; the original is as issued, with the payment made with the sale alone.
    final balance = copy ? invoiceBalanceFor(ref, invoice) : balanceOfSaleFor(ref, invoice);
    final owed = owedNow(ref, invoice);
    final credited = creditedInvoiceOf(ref, invoice);
    var xml = '';
    Uint8List? icc;
    if (!copy && workspace != null) {
      xml = await facturXmlOf(
        ref,
        invoice,
        seller: sellerOf(invoice, workspace),
        buyer: buyerOf(invoice, workspace),
        iban: workspaceIban(workspace),
        reference: reference,
      );
      if (eInvoiceRouteFor(workspace.countryCode, reference: reference) !=
          null) {
        icc = (await rootBundle.load('assets/pdf/sRGB2014.icc')).buffer
            .asUint8List();
      }
    }
    stopUnlessShown(ref, invoice.workspaceId);
    if (!context.mounted) return (pdf: Uint8List(0), xml: '');
    final made = await buildInvoicePdfFile(
      context,
      invoice,
      InvoicePdfFileOptions(
        reference: reference,
        reportImage: DocumentPictures(ref, of: invoice.workspaceId).named,
        memberTerms: memberTerms,
        people: people,
        dueAt: dueAt,
        copy: copy,
        facturXml: icc == null ? '' : xml,
        colorProfile: icc,
        template: template,
        workspace: workspace,
        balance: balance,
        owed: owed,
        credited: credited,
      ),
    );
    stopUnlessShown(ref, invoice.workspaceId);
    return (pdf: Uint8List.fromList(made.bytes), xml: xml);
  }
}

/// What a copy says about itself, or null for the original.
String Function(AppLocalizations)? _whyACopy(InvoiceDocument document) =>
    switch (document.source) {
      InvoiceDocumentSource.refused => (l10n) => l10n.invoiceOriginalRefused(
        document.why,
      ),
      InvoiceDocumentSource.original => null,
      InvoiceDocumentSource.notKept => (l10n) => l10n.invoiceOriginalNotKept,
      InvoiceDocumentSource.mismatch => (l10n) => l10n.invoiceOriginalMismatch,
      InvoiceDocumentSource.tooLarge => (l10n) => l10n.invoiceOriginalTooLarge,
      InvoiceDocumentSource.notYetKept => (
        l10n,
      ) => l10n.invoiceOriginalNotYetKept,
    };

/// #4120 — what an archive or an export files for an invoice: its bytes, the
/// stored CII when they are its original, and where they came from.
typedef FiledVoucher = ({
  List<int> bytes,
  String fileName,
  InvoiceDocumentSource source,
  String why,
  String? xml,
});

/// #4120 — the invoices of [invoices] that [filed] holds without their stored
/// original, in order, for the summary of an archive or an export. With
/// [filesXml] (an export that files the CII beside the PDF), an original whose
/// stored CII no longer matches its digest is named too: its structured part
/// was built again.
List<FiledWithoutOriginal> withoutOriginal(
  List<Invoice> invoices,
  Map<String, FiledVoucher> filed, {
  bool filesXml = false,
}) => [
  for (final i in invoices)
    if (filed[i.id] case final v?)
      if (v.source != InvoiceDocumentSource.original)
        (number: i.number, source: v.source, why: v.why)
      else if (filesXml && v.xml == null)
        (
          number: i.number,
          source: InvoiceDocumentSource.mismatch,
          why: 'its stored structured part does not match its digest and was built again',
        ),
];
