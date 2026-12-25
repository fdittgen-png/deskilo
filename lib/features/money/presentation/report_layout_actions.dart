// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #875 — where a positioned layout takes over from the bands.
//
// Two documents can carry a layout: the invoice (and the proforma that
// borrows it) and every letter document. Both paths do the same three
// things — run the design against the data, fetch the images it names,
// draw it — and both fall back to the bands on a failure, with a trace
// that names the document, the element path and the cause. Kept out of
// invoice_actions.dart, which is at its budget and about the invoice.
import 'dart:typed_data';

import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_document_model/paper.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/country/country_catalog.dart';
import '../../../core/failure/action_stopped.dart';
import '../../../core/text/collation.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/address_window.dart';
import '../domain/invoice_issuer_country.dart';
import '../domain/invoice_pdf_template.dart' show InvoicePdfTemplate;
import '../domain/invoice_report.dart';
import '../domain/pinned_pdf.dart';
import '../domain/report_kind.dart';
import '../domain/report_layout/layout_render.dart';
import '../providers/money_providers.dart';
import 'design_fallbacks.dart' show designFallbacks;
import 'invoice_documents.dart';
import 'printed_design.dart';

/// #3852 — how a positioned design is printed this time: the words and
/// marks every page carries, what the document adds to the design, and
/// the paper it is printed on (the design's own page names the paper it
/// was made on).
class LayoutPrint {
  const LayoutPrint({
    required this.documentTitle,
    required this.pageLabel,
    this.watermark = '',
    this.signatureLabel = '',
    this.signature = '',
    this.numberFirstPage = false,
    this.leadingBody = const [],
    this.additionalBody = const [],
    this.newDocument,
    this.lastPage,
    this.paper,
    this.datedAt,
  });

  final String documentTitle;
  final String pageLabel;
  final String watermark;
  final String signatureLabel;
  final String signature;

  /// Whether page 1 says its number too, as its kind asks for
  /// ([ReportKind.numbersFirstPage]).
  final bool numberFirstPage;

  /// What stands before the design's body and after it, whatever the design
  /// says; after it, a [NamedDrawing] the design places stands there instead.
  final List<pw.Widget> leadingBody;
  final List<pw.Widget> additionalBody;

  /// Makes the file the pages go into, with its author, its colour profile
  /// and its attachment; null makes a plain one.
  final pw.Document Function()? newDocument;
  final pw.Page? lastPage;

  /// The paper of the document; null prints the design on its own page.
  final Paper? paper;

  /// #3853 — the instant an issued document is dated by: its bytes then
  /// depend on what it says alone, never on when it is rendered. Null for a
  /// document made now.
  final DateTime? datedAt;
}

/// Why the engine refused a layout, worded as the check of a design file prints it:
/// the class of the error, the place in the layout, and the cause where there is one.
String layoutRefusalText(LayoutException e) =>
    '${e.error.name}: ${e.detail}${e.cause == null ? '' : '\n\n${e.cause}'}';

/// Traces that [design] ("report layout for INV-2026-0047") was refused by
/// [e], with the place in the design, and what is done [instead]. The words of
/// the refusal and its cause stay out: a design is read filled, so they may
/// quote what a real document says.
void traceRefusedDesign(String design, LayoutException e, StackTrace st, {required String instead}) =>
    TraceLogger.instance.warn(
      'money',
      '$design failed at ${_placeWithoutValues(e)} (${e.error.name}) — $instead instead',
      stackTrace: e.stackTrace ?? st,
    );

/// The place of [e] as far as it is the design's own: elements, the name of an
/// attribute, a placeholder. What a person reads names the value there too.
String _placeWithoutValues(LayoutException e) => switch (e.error) {
      // the value of the attribute follows its name
      LayoutError.badAttribute || LayoutError.badUnit => e.place.split('="').first,
      // the text follows the element it stands in
      LayoutError.looseText => e.place.split(': ').first,
      // the place is the value itself, or a line of the filled layout
      LayoutError.unsupportedVersion || LayoutError.malformed => 'report-layout',
      LayoutError.notALayout ||
      LayoutError.unknownElement ||
      LayoutError.liquid ||
      LayoutError.tooTall ||
      LayoutError.doubledZone => e.place,
    };

/// The file that [print] makes of [report], a letter on bands. Own bands that
/// the page has no room for are traced under the [kind] of the letter and
/// reported, and the letter comes out on the bands behind them.
Future<T> printReportBands<T>(
  InvoiceReport report, {
  required String kind,
  required Future<T> Function(InvoiceReport report) print,
}) async {
  try {
    return await print(report);
  } on LayoutException catch (e, st) {
    final behind = report.behind;
    if (behind == null) rethrow;
    traceRefusedDesign('report bands for $kind', e, st, instead: 'printing the shipped bands');
    designFallbacks.add();
    return print(behind().onPaper(report.paper).withNumberFirstPage(report.numberFirstPage));
  }
}

/// Renders [layoutXml] against [data] into a PDF, printed as [print]
/// says, or returns null after
/// tracing why — the #470 contract that a broken design never blocks a
/// document. [what] names the document in the trace, because a trace that
/// cannot say which document failed is a trace someone has to reproduce: an
/// invoice by its number ("INV-2026-0047"), every other one by its kind
/// ("agreement"), never by its title, which often holds a person's name.
Future<Uint8List?> tryLayoutPdf({
  required String layoutXml,
  required Map<String, Object?> data,
  required String what,
  required LayoutPrint print,
  required Future<pw.Font> Function(String asset) font,
  Future<Uint8List?> Function(String name)? image,
}) async {
  try {
    final made = renderLayoutDocument(layoutXml, data);
    final paper = print.paper;
    final document = paper == null ? made : made.onPaper(paper);
    final images = <String, Uint8List>{};
    if (image != null) {
      for (final name in layoutDocumentImageNames(document)) {
        final bytes = await image(name);
        if (bytes != null) images[name] = bytes;
      }
    }
    final bytes = await buildLayoutPdf(
      document: document,
      data: data,
      documentTitle: print.documentTitle,
      pageLabel: print.pageLabel,
      images: images,
      watermark: print.watermark,
      signatureLabel: print.signatureLabel,
      signature: print.signature,
      numberFirstPage: print.numberFirstPage,
      leadingBody: print.leadingBody,
      additionalBody: print.additionalBody,
      newDocument: print.newDocument,
      lastPage: print.lastPage,
      baseFont: await font('assets/fonts/Roboto-Regular.ttf'),
      boldFont: await font('assets/fonts/Roboto-Bold.ttf'),
    );
    final at = print.datedAt;
    return at == null ? bytes : pinnedPdf(bytes, at);
  } on ActionStopped {
    rethrow; // no other design makes up for the business having changed
  } on LayoutException catch (e, st) {
    traceRefusedDesign('report layout for $what', e, st, instead: 'rendering the bands');
    return null;
  } on Object catch (e, st) {
    // #874 — an image store or font that cannot be reached must not
    // block a legal document either: the bands still render.
    TraceLogger.instance.warn(
      'money',
      'report layout for $what could not be built — rendering the bands instead',
      // the type alone: the text of an error may quote what the document says
      error: e.runtimeType,
      stackTrace: st,
    );
    return null;
  }
}

/// #3852 — the paper the business's letters and reports made now are
/// printed on: its own choice, else its country's usual paper; #5115: null
/// (each design's own) while the business is loading or its country is not
/// listed, never another country's.
Paper? businessPaperOf(WidgetRef ref) {
  final workspace = ref.read(currentWorkspaceProvider).value;
  return Paper.fromWire(workspace?.paper) ??
      CountryCatalog.lookup(workspace?.countryCode)?.paper;
}

/// #4119 -- the paper the document [kindId] is shown and printed on when it
/// is made now: the business's paper where the kind declares it, else null
/// (the design's own).
Paper? kindPaperOf(WidgetRef ref, String kindId, {int reminderLevels = 9}) =>
    reportKindById(kindId, reminderLevels: reminderLevels)
        ?.printedOn(businessPaperOf(ref));

/// The design that prints the document [kindId] of the open workspace now, in
/// [language] and with the words of [l10n]: [printedDesignOf] with the template,
/// the features and the country that were read. The designer gives its unsaved
/// [draft], which stands for the template the business saved.
PrintedDesign workspaceDesignOf(
  WidgetRef ref,
  String kindId, {
  required AppLocalizations l10n,
  String language = '',
  InvoicePdfTemplate? draft,
}) => printedDesignOf(
  draft ?? invoicePdfTemplateFor(ref),
  kindId,
  language: language,
  features: ref.read(enabledFeaturesSyncProvider),
  countryCode: ref.read(currentWorkspaceProvider).value?.countryCode ?? '',
  l10n: l10n,
);

/// The positioned layout that prints letter [docId] in [language], or null
/// when its bands do ([workspaceDesignOf]).
LayoutDesign? letterLayoutXml(
  WidgetRef ref, {
  required String docId,
  required AppLocalizations l10n,
  String language = '',
}) => switch (workspaceDesignOf(ref, docId, language: language, l10n: l10n)) {
  final LayoutDesign layout => layout,
  BandDesign() => null,
};

/// The library image named [name], for a layout rendered with a [ref].
Future<Uint8List?> layoutImage(WidgetRef ref, String name) async {
  final exact = await ref.read(reportImageBytesProvider(name).future);
  if (exact != null) return exact;
  // #920 — the SHIPPED layouts ask for an image called `logo`, because a
  // default cannot know what the owner called theirs. Nobody uploads a
  // file named exactly "logo": theirs is "coworking-logo-1-jpg" or
  // whatever the phone produced, so the letter came out without it while
  // the banded template — which references the real name — showed it.
  //
  // So `logo` is a ROLE, not a file name: the library's own logo is the
  // one named after it, else the only image there is. Anything else
  // stays an exact lookup, because a design that names a picture means
  // that picture.
  if (name != _logoRole) return null;
  final names = await ref.read(reportImagesProvider.future);
  final named = names.firstWhere(
    (n) => foldForSearch(n).contains(_logoRole),
    orElse: () => names.length == 1 ? names.first : '',
  );
  if (named.isEmpty) return null;
  return ref.read(reportImageBytesProvider(named).future);
}

/// The name the shipped layouts use for "the workspace's own mark".
const String _logoRole = 'logo';

/// The design that prints the file of [invoice] (or its proforma) in
/// [language], with the seller's country as the invoice froze it. With the pages
/// of regrouped invoices behind it, it prints on bands: the layout engine makes
/// one document.
PrintedDesign invoiceDesignOf(
  Invoice invoice,
  InvoicePdfFileOptions options, {
  required String language,
  required Set<WorkspaceFeature> features,
  required AppLocalizations l10n,
}) {
  final design = printedDesignOf(
    options.template,
    options.proforma ? 'proforma' : 'invoice',
    language: language,
    features: features,
    countryCode: invoiceIssuerCountry(invoice, businessCountry: options.workspace?.countryCode ?? ''),
    l10n: l10n,
  );
  return options.annexInvoices.isEmpty ? design : design.onBands;
}

/// #869 — the envelope window: the template's explicit choice wins,
/// otherwise the seller's country decides the side. Off entirely when
/// the workspace has not enabled the feature.
AddressWindow invoiceAddressWindowOf(
  InvoicePdfFileOptions options,
  Set<WorkspaceFeature> features,
) => features.contains(WorkspaceFeature.invoiceAddressWindow)
    ? (options.template.addressWindow ??
          addressWindowForCountry(options.workspace?.countryCode ?? ''))
    : AddressWindow.off;
