// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1061 / #1048 task 3.2 — DOCUMENT GENERATION: which document, for whom,
// rendered to bytes. Split out of invoice_actions.dart, which keeps the
// dialogs and the actions the buttons run. Nothing here opens a sheet or
// shows a notice; everything here returns a document or a fact about
// one.
import 'dart:async';
import 'dart:typed_data';

import 'package:deskilo_document_model/layout_units.dart' show LayoutException;
import 'package:deskilo_document_model/paper.dart';
import 'package:deskilo_document_pdf/named_drawing.dart' show NamedDrawing;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/files/file_names.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/language_words.dart';
import '../../../core/locale/report_language.dart';
import '../../../core/trace/timings/timing_hooks.dart' show traceTask;
import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../../events/providers/event_providers.dart';
import '../../plan/providers/accessory_providers.dart';
import '../../plan/providers/floor_plan_providers.dart';
import '../domain/invoice_line_text.dart';
import '../domain/invoice_pdf.dart';
import '../domain/invoice_pdf_sheet.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/invoice_report.dart';
import '../domain/report_data.dart';
import '../domain/report_data_balance.dart';
import '../domain/report_kind.dart';
import '../domain/seller_address.dart';
import '../providers/money_providers.dart';
import '../providers/money_workspace_seam.dart';
import '../providers/usage_providers.dart';
import 'design_fallbacks.dart';
import 'invoice_actions.dart' show requireWorkspaceTaxReference, workspaceTaxReference;
import 'invoice_document_locale.dart';
import 'invoice_factur_x_xml.dart';
import 'invoice_payment_code.dart';
import 'invoice_pdf_file_options.dart';
import 'invoice_pdf_file_parts.dart';
import 'invoice_status.dart';
import 'period_label.dart';
import 'printed_design.dart';
import 'report_facts_of.dart';
import 'report_layout_actions.dart';
import 'report_strings_l10n.dart';
import 'swiss_qr_page.dart';

// #3742 — the documents' policies, read before any of them is drawn.
export 'document_policies.dart' show readDocumentPolicies;
export 'invoice_payment_code.dart' show owedNow;
export 'invoice_pdf_file_options.dart';
export 'invoice_reminder_letter.dart';
export 'letter_doc_pdf.dart';
export 'printed_design.dart' show LayoutDesign;
export 'report_facts_of.dart'
    show invoiceBalanceFor, memberCapacityFor, memberTermsFor;
export 'report_image_resolve.dart' show resolveReportImages;

/// Renders the signed PDF. Every context-derived value is captured BEFORE
/// the first await (use_build_context_synchronously).
/// The active workspace's PDF template (#454) — empty when the
/// invoicePdfTemplate feature is off, so switching the flag off takes
/// the text off every future render without touching the template. A
/// SYNC read: the invoices hub watches the provider, so it is warm
/// before any render action can be tapped.
InvoicePdfTemplate invoicePdfTemplateFor(WidgetRef ref) =>
    ref
        .read(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.invoicePdfTemplate)
    // #3742 — the owner's template, read: a document is never printed
    // without its texts because the read had not answered.
    ? ref.read(invoicePdfTemplateProvider).requireValue
    : InvoicePdfTemplate.empty;

/// #910 — the day the invoice falls due: the issue date plus the delay
/// the workspace's reminder rules define, which is the same delay the
/// journey counts down (`invoice_journey.dart`). One source, so the
/// document and the app can never state two different deadlines.
///
/// #1913 — the date frozen at issue (`invoice_maturities`) wins, so
/// editing the rules never moves an issued invoice's due date; an
/// invoice from before 0331 keeps the date its document always printed.
DateTime invoiceDueAt(WidgetRef ref, Invoice invoice) =>
    invoice.dueOn ??
    invoice.issuedAt.add(
      Duration(
        // #3742 — the business's own rules, read: never the defaults.
        days: ref.read(dunningRulesProvider).requireValue.firstAfterDays,
      ),
    );

/// The l10n bundle of a target DOCUMENT language (#496) — what a
/// letter renders with when its reader's language differs from the UI. Throws
/// when the language cannot be fetched: no document is made in another one.
Future<AppLocalizations> l10nForLanguage(String language) =>
    loadAppLocalizations(Locale(language));

/// The words of a letter in [language], which its maker has waited for; '' is
/// the reader's, and refused while the page only stands in English for it.
AppLocalizations letterWordsOf(BuildContext context, String language) {
  if (language.isNotEmpty) return wordsInMemory(language);
  if (AppLanguage.missingOf(context) case final missing?) {
    throw StateError('the reader\'s language "$missing" could not be fetched');
  }
  return context.l10n;
}

/// The words the document of [invoice] is written in.
Future<AppLocalizations> invoiceWordsOf(WidgetRef ref, Invoice invoice) =>
    l10nForLanguage(invoiceDocumentLocale(ref, invoice).language);

/// Resolves a document's language for a reader (#496): member's
/// preferred → the business's document language → its country's (#3850).
String resolveMemberReportLanguage(WidgetRef ref, {String memberLocale = ''}) {
  final workspace = ref.read(currentWorkspaceProvider).value;
  final country = workspace?.countryCode ?? '';
  return resolveReportLanguage(
    memberLocale: memberLocale,
    workspaceLocale: workspace?.defaultLocale ?? '',
    countryLanguages: workspaceTaxReference(ref)?.documentLanguagesOf(country)?.languages ?? const [],
  );
}

/// #3850 — [invoiceDocumentLocaleOf] for the current workspace.
DocumentLocale invoiceDocumentLocale(WidgetRef ref, Invoice invoice) {
  final workspace = ref.read(currentWorkspaceProvider).value;
  return invoiceDocumentLocaleOf(invoice, country: workspace?.countryCode ?? '',
      locale: workspace?.defaultLocale ?? '', reference: workspaceTaxReference(ref));
}

/// #3850 — [businessDocumentLocaleOf] for the current workspace.
DocumentLocale businessDocumentLocale(WidgetRef ref) {
  final workspace = ref.read(currentWorkspaceProvider).value;
  return businessDocumentLocaleOf(country: workspace?.countryCode ?? '',
      locale: workspace?.defaultLocale ?? '', reference: workspaceTaxReference(ref));
}

/// Warms every provider the #494 letter-document builders read, so the
/// SYNC data builders see loaded values (the invoice-hub warming idiom).
Future<void> warmLetterDocProviders(WidgetRef ref, String docId) async {
  Future<void> quiet(Future<void> Function() load) async {
    try {
      await load();
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'letter-doc provider warm failed',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<void> floorPlans() => quiet(() async {
    for (final level in await ref.read(levelsProvider.future)) {
      await ref.read(floorPlanProvider(level.id).future);
    }
  });

  await quiet(() => ref.read(invoicePdfTemplateProvider.future));
  final document = ReportDocument.fromId(docId);
  if (document == ReportDocument.agreement) {
    await quiet(() => ref.read(feeBandsProvider.future));
    await quiet(() => ref.read(servicesProvider.future));
    await quiet(() => ref.read(packagesProvider.future));
    await quiet(() => ref.read(accessoriesProvider().future));
    await floorPlans();
  } else if (document == ReportDocument.payments) {
    await quiet(() => ref.read(myLedgerProvider.future));
    await quiet(() => ref.read(eventsProvider.future));
  } else if (document == ReportDocument.workspace) {
    await quiet(() => ref.read(workspaceMembersProvider.future));
    await quiet(() => ref.read(feeBandsProvider.future));
    await quiet(() => ref.read(servicesProvider.future));
    await quiet(() => ref.read(openWeekdaysProvider.future));
    await floorPlans();
  }
  await quiet(() => ref.read(memberNamesAsSentProvider)); // a letter names the true people
}

/// #3680 — what Retry asks again: the sources [warmLetterDocProviders] reads.
void refreshLetterDocSources(WidgetRef ref, String docId) {
  final document = ReportDocument.fromId(docId);
  <ProviderOrFamily>[
    invoicePdfTemplateProvider, ...memberNameReads,
    if (document == ReportDocument.agreement ||
        document == ReportDocument.workspace) ...[
      feeBandsProvider, servicesProvider, levelsProvider, floorPlanProvider],
    if (document == ReportDocument.agreement) ...[packagesProvider, accessoriesProvider],
    if (document == ReportDocument.workspace) ...[workspaceMembersProvider, openWeekdaysProvider],
    if (document == ReportDocument.payments) ...[myLedgerProvider, eventsProvider],
    if (document == ReportDocument.usage) ...[memberStatementProvider, usageReadProvider],
  ].forEach(ref.invalidate);
}

/// Renders letter document [docId] through the workspace's template
/// bands (or the shipped default — a broken template never blocks, the
/// #470 contract; own bands that do not render are reported to the person).
InvoiceReport renderLetterDoc(
  BuildContext context,
  WidgetRef ref, {
  required String docId,
  required Map<String, Object?> data,
  // #496 — the TARGET language; '' renders in the UI language.
  String language = '',
}) {
  final l10n = letterWordsOf(context, language);
  final template = invoicePdfTemplateFor(ref).forLocale(language);
  final design = workspaceDesignOf(ref, docId, language: language, l10n: l10n);
  final BandDesign(:bands, :own, shipped: shippedBands) = design.onBands;
  // #880 — the owner's texts ride beside the data for every document.
  final texted = withOwnerTexts(data, template.texts);
  InvoiceReport shipped() => renderReportBands(bands: shippedBands, data: texted)!.numberedFor(docId);
  if (!own) return shipped();
  final printed = renderReportBands(bands: bands, data: texted);
  if (printed != null) return printed.numberedFor(docId).backedBy(shipped);
  // Bands behind a layout are only its substitute: which design the paper then
  // lost is known where the layout is printed, and is reported there.
  if (design is BandDesign) designFallbacks.add();
  return shipped();
}

/// #917 — the word every document of a DEVELOPMENT workspace carries,
/// '' from a real one. One source, so an invoice, a statement, a VAT
/// report and a reminder all say it the same way.
String developmentMark(BuildContext context, WidgetRef ref) =>
    (ref.read(currentWorkspaceProvider).value?.isDevelopment ?? false)
        ? (context.l10n.developmentWatermark)
        : '';


Future<pw.Font> _asset(String asset) async =>
    pw.Font.ttf(await rootBundle.load(asset));

Future<({List<int> bytes, String fileName})> buildInvoicePdfFile(
  BuildContext context,
  Invoice invoice,
  InvoicePdfFileOptions options,
) => traceTask('invoice pdf', () async { // #4731
  final code = await invoicePaymentCode(invoice, options);
  if (code == null) return _invoicePdfFile(invoice, options);
  // The code never costs a page: a document it would lengthen goes out without it.
  final coded = await _invoicePdfFile(invoice, options, code: code);
  if (pdfPageCount(coded.bytes) == 1 || !context.mounted) return coded;
  final plain = await _invoicePdfFile(invoice, options);
  return pdfPageCount(coded.bytes) > pdfPageCount(plain.bytes) ? plain : coded;
});

/// The invoice's file, with the payment [code] when it is given one. Its own
/// design never holds it back: one that is refused is reported to the person,
/// and the built-in sheet stands behind it.
Future<({List<int> bytes, String fileName})> _invoicePdfFile(
  Invoice invoice,
  InvoicePdfFileOptions options, {
  pw.Widget? code,
}) async {
  // #3850 — the document's language and conventions: frozen by the server
  // at issue, else the business's; never those of the person printing.
  final workspace = options.workspace;
  final locale = invoiceDocumentLocaleOf(invoice, country: workspace?.countryCode ?? '',
      locale: workspace?.defaultLocale ?? '', reference: options.reference);
  final language = locale.language;
  final l10n = await l10nForLanguage(language);
  final proforma = options.proforma;
  final template = options.template.forLocale(language);
  final formatLocale = locale.formatLocale;
  final periodLabel = invoicePeriodLabelOf(language, invoice);
  final said = documentStringsIn(l10n, locale);
  final reportData = {
    ...invoiceReportData(
      said,
      invoice,
      memberTerms: options.memberTerms,
      proforma: proforma,
      copy: options.copy,
      workspace: workspace,
      dueAt: options.dueAt,
      memberCapacity: options.memberCapacity,
      reference: options.reference,
    ),
    ...options.people.data,
    ...invoiceBalanceData(said, invoice.currency, options.balance),
    if (code != null) paymentCodeName: true,
  };
  final features = effectiveFeatures(
    resolveEnabledFeatures(workspace?.featureFlags ?? const {}),
  );
  final strings = invoicePdfStringsOf(
    invoice,
    settledIn: options.settledIn,
    development: workspace?.isDevelopment ?? false,
    l10n: l10n,
    localeName: language,
  );
  final stem = _invoiceFileStem(invoice, proforma: proforma, periodLabel: periodLabel, l10n: l10n);
  // Not the file's name: it holds the customer's, which has no place in a trace.
  final what = invoice.number.isEmpty ? 'a proforma of $periodLabel' : invoice.number;
  final design = invoiceDesignOf(invoice, options, language: language, features: features, l10n: l10n);
  // #3852 — the paper frozen at issue; an invoice issued before it, A4.
  final paper = Paper.fromWire(invoice.paper) ?? Paper.a4;
  final dateFormat = DateFormat.yMMMd(language);
  final annexes = invoiceAnnexesOf(
    invoice,
    options.annexInvoices,
    dateFormat,
    l10n: l10n,
    localeName: language,
  );
  // #2360 — a Swiss seller's invoice ends on the QR-bill its customer pays with.
  final qrPage = await swissQrPageFor(
    l10n,
    invoice,
    workspace?.paymentInstructions ?? const {},
    workspace?.countryCode ?? '',
    proforma: proforma,
    font: _asset,
  );
  final association = InvoiceLegal.fromJson(workspace?.invoiceLegal ?? const {}).isAssociation;
  final words = reportStringsOf(l10n, formatLocale: formatLocale);
  final baseFont = await _asset('assets/fonts/Roboto-Regular.ttf');
  final boldFont = await _asset('assets/fonts/Roboto-Bold.ttf');
  // What the paper says of the invoice, before any design: the layout and the
  // bands both print into the file and between the legal parts made from it.
  InvoicePdfRequest printedWith(InvoiceReport? report, [Map<String, Uint8List> reportImages = const {}]) => InvoicePdfRequest(
    qrBillPage: qrPage,
    paymentCode: code,
    addressWindow: invoiceAddressWindowOf(options, features),
    paper: paper,
    // the plain sheet, where no design renders, says the same of the seller
    invoice: invoice.copyWith(
      workspaceAddress: invoiceSellerBlock(said, invoice, workspace), issuerName: options.people.issuedBy),
    balance: options.balance,
    reportImages: reportImages,
    lineText: (line) => invoiceLineTextFor(words, invoice, line,
        liveAssociation: association),
    activityText: (entry) => annexEntryText(words, entry),
    strings: strings,
    // #5121 -- every amount of the printed invoice names a shared symbol's
    // currency by its code (#3851), on the banded sheet as on a layout.
    money: documentMoneyFormat(invoice.currency, locale: formatLocale).formatMinor,
    dateLabel: dateFormat.format(invoice.issuedAt),
    // the stored title is the raw period ('2026-07'), never printed
    periodLabel: invoicePeriodText(said, invoice, dateFormat),
    annexes: annexes,
    proforma: proforma,
    copy: options.copy,
    facturXml: options.facturXml,
    colorProfile: options.colorProfile,
    report: report,
    baseFont: baseFont,
    boldFont: boldFont,
  );
  if (design is LayoutDesign) {
    final request = printedWith(null);
    final sheet = InvoiceSheet.primary(request, pw.ThemeData.withFont(base: baseFont, bold: boldFont));
    final bytes = await tryLayoutPdf(
      layoutXml: design.xml,
      data: withOwnerTexts(reportData, template.texts),
      what: what,
      print: LayoutPrint(
        documentTitle: strings.titleLine(invoice.number),
        pageLabel: strings.page,
        watermark: invoiceWatermark(strings, proforma: proforma, voided: invoice.isVoided, copy: options.copy),
        signatureLabel: strings.signature,
        signature: proforma ? '' : invoice.signature,
        lastPage: qrPage,
        newDocument: () => invoicePdfDocument(request),
        leadingBody: sheet.legalBefore,
        additionalBody: [if (code != null) NamedDrawing(paymentCodeName, code), ...sheet.legalAfter],
        paper: paper,
        // #3853 — an issued invoice is dated by its issue, a proforma by now
        datedAt: proforma ? null : invoice.issuedAt,
      ),
      font: _asset,
      image: options.reportImage,
    );
    if (bytes != null) return (bytes: bytes, fileName: '$stem.pdf');
    reportRefusedDesign(design);
  }
  // The design an invoice is shipped with is the built-in sheet: only own bands are rendered.
  final BandDesign(:bands, :own) = design.onBands;
  final report = own ? renderReportBands(bands: bands, data: withOwnerTexts(reportData, template.texts)) : null;
  if (own && report == null) designFallbacks.add();
  final request = printedWith(report, await reportImagesOf(report, options.reportImage));
  return (bytes: await _bandedInvoicePdf(request, what: what, builtIn: () => printedWith(null)), fileName: '$stem.pdf');
}

/// The PDF of [banded]. Own bands that the page has no room for are traced
/// under what the document is called in a trace ([what]) and reported, and the invoice comes out on
/// the [builtIn] sheet, which breaks where it has to.
Future<List<int>> _bandedInvoicePdf(
  InvoicePdfRequest banded, {
  required String what,
  required InvoicePdfRequest Function() builtIn,
}) async {
  try {
    return await buildInvoicePdf(banded);
  } on LayoutException catch (e, st) {
    if (banded.report == null) rethrow;
    traceRefusedDesign('report bands for $what', e, st, instead: 'printing the built-in sheet');
    designFallbacks.add();
    return buildInvoicePdf(builtIn());
  }
}

/// The name of an invoice's file, without its ending. A proforma is named after what it covers — it has no number to be
/// filed under, and must never sit in a folder looking like the invoice.
String _invoiceFileStem(
  Invoice invoice, {
  required bool proforma,
  required String periodLabel,
  required AppLocalizations l10n,
}) =>
    safeFileSlug(!proforma
        ? invoice.number
        : l10n.invoicePdfProformaNamed(
            invoice.number.isEmpty ? '${invoice.clientName} $periodLabel' : invoice.number));

/// FACTUR-X: one PDF that carries the EN 16931 invoice inside it (as CII,
/// the syntax the format mandates). A human opens it and sees the invoice;
/// a platform opens it and finds `factur-x.xml`. This is what French and
/// German small businesses actually hand to their platform.
Future<({List<int> bytes, String fileName})> buildFacturXFile(
  BuildContext context,
  WidgetRef ref,
  Invoice invoice, {
  required InvoiceParty seller,
  required InvoiceParty buyer,
  required String iban,
}) async {
  // Read once: the XML and the PDF both state this reference, whatever
  // happens to the context while the PDF is built.
  final reference = requireWorkspaceTaxReference(ref);
  final words = await invoiceWordsOf(ref, invoice);
  if (!context.mounted) return (bytes: const <int>[], fileName: '');
  final xml = await facturXmlOf(ref, invoice,
      seller: seller, buyer: buyer, iban: iban, reference: reference);
  // PDF/A-3 cannot exist without an embedded output intent.
  final icc = await rootBundle.load('assets/pdf/sRGB2014.icc');
  if (!context.mounted) return (bytes: const <int>[], fileName: '');
  final pdf = await buildInvoicePdfFile(
    context,
    invoice,
    InvoicePdfFileOptions(reference: reference,
      // #920 — through layoutImage, so the shipped layouts' `logo`
      // resolves to whatever the owner actually called theirs.
      reportImage: (String name) => layoutImage(ref, name),
      memberTerms: memberTermsFor(ref, invoice.memberId),
      people: invoicePrintPeopleOf(ref, invoice),
    dueAt: invoiceDueAt(ref, invoice),
    copy: rendersCopy(ref),
    settledIn: settledStampOf(ref, invoice, words),
    owed: owedNow(ref, invoice),
    facturXml: xml,
    colorProfile: icc.buffer.asUint8List(),
    template: invoicePdfTemplateFor(ref),
    workspace: ref.read(currentWorkspaceProvider).value));
  return (
    bytes: pdf.bytes,
    fileName: '${safeFileSlug('facturx ${invoice.number}')}.pdf',
  );
}

/// Whether THIS viewer renders a copy: only an issuer (owner, or an admin
/// with the delegation) holds the original. A member downloading their own
/// invoice gets a document stamped as the duplicate it is.
bool rendersCopy(WidgetRef ref) {
  final me = ref.read(myMemberProvider).value;
  if (me == null) return true;
  return !(me.actsAsOwner || me.canAdminister);
}

/// Records a payment reminder (0066) and hands the invoice PDF to the share
/// sheet with a localized reminder message — mail, WhatsApp, whatever the
/// device offers.
/// #831 — the watermark of a regrouped source: "Regrouped in INV-…", or
/// '' for every other document.
///
/// It is written in [words], those of the document it is printed on.
String settledStampOf(WidgetRef ref, Invoice invoice, AppLocalizations words) {
  if (!invoice.isFolded) return '';
  final number = settledByNumberOf(
    invoice,
    // #3680 — a settled stamp is printed from the archive as read.
    ref.read(invoicesProvider).requireValue,
  );
  return words.invoicePdfSettledIn(number);
}
