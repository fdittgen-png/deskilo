// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one answer to "which design prints this document". The file, the screen
// and the designer ask here, so none of them can show a design that another
// does not print.
import '../../../l10n/app_localizations.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/report_kind.dart';
import '../providers/money_workspace_seam.dart' show WorkspaceFeature;
import 'report_defaults.dart';
import 'report_layout_defaults.dart';

/// What prints a document: a layout with a place for each element, or bands.
sealed class PrintedDesign {
  const PrintedDesign({required this.own});

  /// Whether the business made this design, rather than the app shipping it.
  /// Only a refused design of its own is said to a person.
  final bool own;

  /// The bands this document has: the ones that print, or the ones that stand
  /// behind a layout and print when it is refused or cannot be used.
  BandDesign get onBands;
}

/// A document printed by the positioned layout [xml].
class LayoutDesign extends PrintedDesign {
  const LayoutDesign(this.xml, {required super.own, required this.onBands});

  /// The `<report-layout>` itself.
  final String xml;

  @override
  final BandDesign onBands;
}

/// A document printed by its [bands].
class BandDesign extends PrintedDesign {
  const BandDesign(this.bands, {required super.own, required this.shipped});

  /// The bands that print: the business's own, or [shipped].
  final ReportBands bands;

  /// The bands the app ships for the document, which stand behind own ones.
  final ReportBands shipped;

  @override
  BandDesign get onBands => this;
}

/// The design that prints a document of [kindId] in [language]: the
/// business's layout, else its bands, else the standard letter, else the
/// shipped bands, each as [template] has it for that language. A proforma
/// without a design of its own takes the invoice's, in the same order.
///
/// Without the layouts among the [features], and for a document that takes no layout, bands print. [countryCode] is the seller's, which decides the words of its tax
/// and the side of the address window. A shipped design speaks the words of
/// [l10n], the language the document is written in.
PrintedDesign printedDesignOf(
  InvoicePdfTemplate template,
  String kindId, {
  required String language,
  required Set<WorkspaceFeature> features,
  required String countryCode,
  required AppLocalizations l10n,
}) {
  final seen = template.forLocale(language);
  ReportKind? kindOf(String id) => reportKindById(id, reminderLevels: kMaxReminderLevels);
  ReportBands ownBandsOf(String id) => switch (kindOf(id)) {
    final kind? => bandsOf(seen, kind),
    null => ReportBands.empty,
  };

  // The kinds whose design may print this document, its own before the other.
  final lenders = [kindId, if (kindOf(kindId)?.slot is ReportProformaSlot) 'invoice'];
  final designed = lenders.map(ownBandsOf).where((bands) => bands.hasBands).firstOrNull;
  final shipped = defaultBandsForDoc(kindId, l10n);
  final onBands = BandDesign(designed ?? shipped, own: designed != null, shipped: shipped);
  final takesLayout = kindOf(kindId)?.takesLayout ?? true;
  if (!takesLayout || !features.contains(WorkspaceFeature.reportLayouts)) return onBands;
  for (final id in lenders) {
    final layout = seen.layoutFor(id);
    if (layout != null) return LayoutDesign(layout, own: true, onBands: onBands);
    if (ownBandsOf(id).hasBands) return onBands;
  }
  final standard = resolveLayoutXmlFor(
    template: seen,
    kindId: lenders.last,
    countryCode: countryCode,
    letterStandard: features.contains(WorkspaceFeature.letterStandard),
    l10n: l10n,
  );
  return standard == null ? onBands : LayoutDesign(standard, own: false, onBands: onBands);
}
