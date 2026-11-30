// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1061 / #1048 task 3.2 — DOCUMENT GENERATION: which document, for whom,
// rendered to bytes. Split out of invoice_actions.dart, which keeps the
// dialogs and the actions the buttons run. Nothing here opens a sheet or
// shows a notice; everything here returns a document or a fact about
// one.
import 'dart:async';
import 'dart:typed_data';

import 'package:deskilo_document_model/paper.dart';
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
import '../../../core/jurisdiction/installed_invoice_rules.dart';
import '../../../core/jurisdiction/installed_payment_slips.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/locale/report_language.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../../events/providers/event_providers.dart';
import '../../plan/providers/accessory_providers.dart';
import '../../plan/providers/floor_plan_providers.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/invoice_line_text.dart';
import '../domain/invoice_pdf.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/invoice_report.dart';
import '../domain/report_data.dart';
import '../domain/report_kind.dart';
import '../providers/money_providers.dart';
import '../providers/usage_providers.dart';
import 'invoice_actions.dart' show requireWorkspaceTaxReference, workspaceTaxReference;
import 'invoice_document_locale.dart';
import 'invoice_pdf_file_parts.dart';
import 'invoice_status.dart';
import 'period_label.dart';
import 'report_defaults.dart';
import 'report_facts_of.dart';
import 'report_layout_actions.dart';
import 'report_strings_l10n.dart';
import 'swiss_qr_page.dart';

// #3742 — the documents' policies, read before any of them is drawn.
export 'document_policies.dart' show readDocumentPolicies;
export 'invoice_reminder_letter.dart';
export 'letter_doc_pdf.dart';
export 'report_facts_of.dart' show memberCapacityFor, memberTermsFor;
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

/// #4481 — [invoicePdfTemplateFor] where nothing watched the template before the document is made (the till): the
/// read is awaited.
Future<InvoicePdfTemplate> invoicePdfTemplateRead(WidgetRef ref) async =>
    ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.invoicePdfTemplate)
        ? await ref.read(invoicePdfTemplateProvider.future)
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
/// letter renders with when its reader's language differs from the UI.
AppLocalizations l10nForLanguage(String language) =>
    lookupAppLocalizations(Locale(language));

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
  await quiet(() => ref.read(memberNamesProvider.future));
}

/// #3680 — what Retry asks again: the sources [warmLetterDocProviders] reads.
void refreshLetterDocSources(WidgetRef ref, String docId) {
  final document = ReportDocument.fromId(docId);
  <ProviderOrFamily>[
    invoicePdfTemplateProvider, memberNamesProvider,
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
/// #470 contract).
InvoiceReport renderLetterDoc(
  BuildContext context,
  WidgetRef ref, {
  required String docId,
  required Map<String, Object?> data,
  // #496 — the TARGET language; '' renders in the UI language.
  String language = '',
}) {
  final l10n = language.isEmpty
      ? context.l10n
      : l10nForLanguage(language);
  final template = invoicePdfTemplateFor(ref).forLocale(language);
  final bands = template.docBands(docId) ?? defaultBandsForDoc(docId, l10n);
  // #880 — the owner's texts ride beside the data for every document.
  final texted = withOwnerTexts(data, template.texts);
  return (renderReportBands(bands: bands, data: texted) ?? renderReportBands(
      bands: defaultBandsForDoc(docId, l10n), data: texted)!).numberedFor(docId);
}

/// #917 — the word every document of a DEVELOPMENT workspace carries,
/// '' from a real one. One source, so an invoice, a statement, a VAT
/// report and a reminder all say it the same way.
String developmentMark(BuildContext context, WidgetRef ref) =>
    (ref.read(currentWorkspaceProvider).value?.isDevelopment ?? false)
        ? (context.l10n.developmentWatermark)
        : '';


/// What [buildInvoicePdfFile] renders besides the invoice itself.
class InvoicePdfFileOptions {
  const InvoicePdfFileOptions({
    required this.reference,
    this.proforma = false,
    this.copy = false,
    this.facturXml = '',
    this.colorProfile,
    this.template = InvoicePdfTemplate.empty,
    this.workspace,
    this.reportImage,
    this.settledIn = '',
    this.annexInvoices = const [],
    this.memberTerms,
    this.dueAt,
    this.memberCapacity,
  });

  /// The workspace's own tax reference the document's mentions are stated on.
  final TaxReferenceSet reference;
  final bool proforma;
  final bool copy;
  final String facturXml;
  final Uint8List? colorProfile;
  final InvoicePdfTemplate template;
  final Workspace? workspace;

  /// #488 — resolves ![name] references; null renders without images.
  final Future<Uint8List?> Function(String name)? reportImage;

  /// #831 — the stamp of a regrouped source ('' otherwise); the callers
  /// with a ref build it with [settledStampOf].
  final String settledIn;

  /// #837 — the invoices this one regrouped, appended after its own
  /// pages as documentation. The caller resolves them, because only it
  /// holds the archive; each is stamped with this document's number.
  final List<Invoice> annexInvoices;

  /// #881 — the member's own conditions; callers holding a ref pass
  /// memberTermsFor(ref, invoice.memberId).
  final PaymentTerms? memberTerms;

  /// #910 — the settlement date the document must state; callers
  /// holding a ref pass invoiceDueAt(ref, invoice).
  final DateTime? dueAt;

  /// #1916 — an unissued document's customer capacity; callers holding a
  /// ref pass memberCapacityFor(ref, invoice.memberId).
  final String? memberCapacity;
}

Future<pw.Font> _asset(String asset) async =>
    pw.Font.ttf(await rootBundle.load(asset));

Future<({List<int> bytes, String fileName})> buildInvoicePdfFile(
  BuildContext context,
  Invoice invoice,
  InvoicePdfFileOptions options,
) async {
  // #3850 — the document's language and conventions: frozen by the server
  // at issue, else the business's; never those of the person printing.
  final workspace = options.workspace;
  final locale = invoiceDocumentLocaleOf(invoice, country: workspace?.countryCode ?? '',
      locale: workspace?.defaultLocale ?? '', reference: options.reference);
  final language = locale.language;
  final l10n = l10nForLanguage(language);
  final localeName = language;
  final proforma = options.proforma;
  final template = options.template.forLocale(language);
  final formatLocale = locale.formatLocale;
  final periodLabel = invoicePeriodLabelOf(language, invoice);
  final reportData = invoiceReportData(
    documentStringsOf(locale),
    invoice,
    memberTerms: options.memberTerms,
    proforma: proforma,
    copy: options.copy,
    workspace: workspace,
    dueAt: options.dueAt,
    memberCapacity: options.memberCapacity,
    reference: options.reference,
  );
  // #476: a proforma renders its OWN bands when the owner set them —
  // else the invoice's, as it always did.
  final bands = proforma
      ? (template.proformaBands ?? template.invoiceBands)
      : template.invoiceBands;
  final features = effectiveFeatures(
    resolveEnabledFeatures(workspace?.featureFlags ?? const {}),
  );
  final strings = invoicePdfStringsOf(
    context,
    invoice,
    settledIn: options.settledIn,
    development: workspace?.isDevelopment ?? false,
    l10n: l10n,
    localeName: localeName,
  );
  // A proforma is named after what it covers — it has no number to be
  // filed under, and must never sit in a folder looking like the invoice.
  final stem = proforma
      ? safeFileSlug(
          l10n.invoicePdfProformaNamed(
            invoice.number.isEmpty
                ? '${invoice.clientName} $periodLabel'
                : invoice.number,
          ),
        )
      : safeFileSlug(invoice.number);
  final layoutXml = invoiceLayoutXmlOf(invoice, options, template, features, l10n);
  // #3852 — the paper frozen at issue; an invoice issued before it, A4.
  final paper = Paper.fromWire(invoice.paper) ?? Paper.a4;
  final dateFormat = DateFormat.yMMMd(localeName);
  final annexes = invoiceAnnexesOf(
    context,
    invoice,
    options.annexInvoices,
    dateFormat,
    l10n: l10n,
    localeName: localeName,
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
  if (layoutXml != null) {
    final bytes = await tryLayoutPdf(
      layoutXml: layoutXml,
      data: withOwnerTexts(reportData, template.texts),
      what: invoice.number.isEmpty ? stem : invoice.number,
      print: LayoutPrint(
        documentTitle: strings.titleLine(invoice.number),
        pageLabel: strings.page,
        watermark: invoiceWatermark(
          strings,
          proforma: proforma,
          voided: invoice.isVoided,
          copy: options.copy,
        ),
        signatureLabel: strings.signature,
        signature: proforma ? '' : invoice.signature,
        lastPage: qrPage,
        paper: paper,
        // #3853 — an issued invoice is dated by its issue, a proforma by now
        datedAt: proforma ? null : invoice.issuedAt,
      ),
      font: _asset,
      image: options.reportImage,
    );
    if (bytes != null) return (bytes: bytes, fileName: '$stem.pdf');
  }
  final report = renderReportBands(bands: bands, data: withOwnerTexts(reportData, template.texts));
  final reportImages = await reportImagesOf(report, options.reportImage);
  final association =
      InvoiceLegal.fromJson(workspace?.invoiceLegal ?? const {}).isAssociation;
  final words = reportStringsOf(l10n, formatLocale: formatLocale);
  final bytes = await buildInvoicePdf(InvoicePdfRequest(
    qrBillPage: qrPage,
    addressWindow: invoiceAddressWindowOf(options, features),
    paper: paper,
    invoice: invoice,
    reportImages: reportImages,
    lineText: (line) => invoiceLineTextFor(words, invoice, line,
        liveAssociation: association),
    activityText: (entry) => annexEntryText(words, entry),
    strings: strings,
    money: moneyFormat(invoice.currency, locale: formatLocale).formatMinor,
    dateLabel: dateFormat.format(invoice.issuedAt),
    // The stored title is the raw period ('2026-07'); the document reads
    // the month like a human would.
    periodLabel: periodLabel,
    annexes: annexes,
    proforma: proforma,
    copy: options.copy,
    facturXml: options.facturXml,
    colorProfile: options.colorProfile,
    report: report,
    baseFont: await _asset('assets/fonts/Roboto-Regular.ttf'),
    boldFont: await _asset('assets/fonts/Roboto-Bold.ttf'),
  ));
  return (bytes: bytes, fileName: '$stem.pdf');
}

/// FACTUR-X: one PDF that carries the EN 16931 invoice inside it (as CII,
/// the syntax the format mandates). A human opens it and sees the invoice;
/// a platform opens it and finds `factur-x.xml`. This is what French and
/// German small businesses actually hand to their platform.
/// The structured e-invoice (CII) of [invoice], the XML a Factur-X PDF
/// embeds: the same positions, due date and terms the PDF prints.
String facturXmlOf(
  BuildContext context,
  WidgetRef ref,
  Invoice invoice, {
  required InvoiceParty seller,
  required InvoiceParty buyer,
  required String iban,
  required TaxReferenceSet reference,
}) {
  final association = ref.read(sellerIsAssociationProvider);
  final words = documentStringsOf(invoiceDocumentLocale(ref, invoice)); // #3850 the PDF's own
  return buildInvoiceCii(EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: invoice,
    seller: seller,
    buyer: buyer,
    iban: iban,
    lineText: (line) => invoiceLineTextFor(words, invoice, line,
        liveAssociation: association),
    // #941 — the same due date and terms the PDF prints.
    dueDate: invoiceDueAt(ref, invoice),
    // #1916 — an issued invoice states the terms frozen with it.
    paymentTerms: invoice.legalClauses?.clauses.paymentTerms ??
        memberTermsFor(ref, invoice.memberId)?.paymentTerms ??
        '',
    reference: reference));
}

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
  final xml = facturXmlOf(context, ref, invoice,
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
    dueAt: invoiceDueAt(ref, invoice),
    copy: rendersCopy(ref),
    settledIn: settledStampOf(context, ref, invoice),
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
String settledStampOf(
  BuildContext context,
  WidgetRef ref,
  Invoice invoice, {
  AppLocalizations? l10n,
}) {
  if (!invoice.isFolded) return '';
  final words = l10n ?? context.l10n;
  final number = settledByNumberOf(
    invoice,
    // #3680 — a settled stamp is printed from the archive as read.
    ref.read(invoicesProvider).requireValue,
  );
  return words.invoicePdfSettledIn(number);
}
