// SPDX-License-Identifier: AGPL-3.0-or-later
import 'invoice_pdf_template.dart';
import 'report_kind.dart';

/// The languages the report editor offers an overlay for (#496); '' is
/// the default template every language falls back to.
const List<String> reportTemplateLanguages = ['en', 'fr', 'de', 'es', 'it'];

/// The key of one unsaved band draft: the document alone in the default
/// language, `lang|doc` in an overlay.
String reportDraftKey(String lang, String doc) =>
    lang.isEmpty ? doc : '$lang|$doc';

/// The template the report editor saves: [stored] with every unsaved
/// edit folded in.
///
/// It starts FROM the stored template, so what this session did not
/// touch is kept as it was: the positioned layouts of other documents,
/// the address window and overlays in languages the editor does not
/// offer.
///
/// [drafts] are the bands by [reportDraftKey], each with its strip of
/// page 2, which is stored as the draft has it: an empty one takes the
/// stored one away. They come with [layoutDrafts], layouts by the same key,
/// '' removing the layout of that language; [textDrafts] are the changed
/// texts of the owner by language, '' being the default language, each by
/// its key and null when it was taken away ([textChanges]).
///
/// A draft whose bands say what would print without them is stored as no
/// bands at all, so that the document goes on following the design that
/// stands in its place ([shipped]). Where a layout would print without them
/// they are stored all the same: they are what makes the document print from
/// bands.
InvoicePdfTemplate assembleReportTemplate({
  required InvoicePdfTemplate stored,
  required Map<String, ReportBands> drafts,
  Map<String, String> layoutDrafts = const {},
  Map<String, Map<String, String?>> textDrafts = const {},
  required ShippedDesigns shipped,
  required int reminderLevels,
}) {
  final kinds = reportKinds(reminderLevels: reminderLevels);
  InvoicePdfTemplate fold(
    InvoicePdfTemplate template,
    String lang,
  ) {
    var next = template;
    for (final kind in kinds) {
      final key = reportDraftKey(lang, kind.id);
      final layout = layoutDrafts[key];
      if (layout != null) next = withLayout(next, kind, layout);
      final draft = drafts[key];
      if (draft != null) next = withBands(next, kind, draft);
    }
    return next;
  }

  var template = fold(stored, '');
  final defaultTexts = textDrafts[''];
  if (defaultTexts != null) template = template.copyWith(texts: _withTexts(template.texts, defaultTexts));
  for (final lang in reportTemplateLanguages) {
    final edited = [...drafts.keys, ...layoutDrafts.keys].any((key) => key.startsWith('$lang|'));
    final texts = textDrafts[lang];
    if (!edited && texts == null) continue;
    var overlay = fold(stored.translations[lang] ?? InvoicePdfTemplate.empty, lang);
    if (texts != null) overlay = overlay.copyWith(texts: _withTexts(overlay.texts, texts));
    template = template.withTranslation(lang, overlay);
  }
  // The default language first, and each kind after the one that lends it its design: a design is compared with what is
  // stored in its place in the end, not with what stood there before.
  for (final lang in ['', ...reportTemplateLanguages]) {
    for (final kind in kinds) {
      final draft = drafts[reportDraftKey(lang, kind.id)];
      if (draft == null || !draft.hasBands) continue;
      if (sameBands(draft, bandsInPlaceOf(template, kind, lang, standardOf: shipped.standardOf))) {
        final without = withoutBandsOf(template, kind, lang);
        if (!shipped.layoutPrints(without, kind, lang)) template = without;
      }
    }
  }
  return template;
}

/// The bands the app ships for the document [doc], in the words of the
/// template language [lang].
typedef StandardBandsOf = ReportBands Function(String lang, String doc);

/// Whether a layout, the business's own or the standard letter, prints the
/// document [kind] in the language [lang] of [template].
typedef LayoutPrints = bool Function(InvoicePdfTemplate template, ReportKind kind, String lang);

/// What prints a document that has no design of its own.
class ShippedDesigns {
  const ShippedDesigns(this.standardOf, {this.layoutPrints = _noLayout});

  /// Gives the bands the app ships.
  final StandardBandsOf standardOf;

  /// Says where a layout comes before them; without a word about it, nowhere.
  final LayoutPrints layoutPrints;

  /// The answer of a business whose documents all print from bands.
  static bool _noLayout(InvoicePdfTemplate template, ReportKind kind, String lang) => false;
}

/// What makes [after] of [before], text by text: the ones that are new or say
/// something else, and null for the ones that are gone.
Map<String, String?> textChanges(Map<String, String> before, Map<String, String> after) => {
      for (final MapEntry(:key, :value) in after.entries)
        if (before[key] != value) key: value,
      for (final key in before.keys)
        if (!after.containsKey(key)) key: null,
    };

/// [texts] with the [changes] that [textChanges] found.
Map<String, String> _withTexts(Map<String, String> texts, Map<String, String?> changes) => {
      for (final MapEntry(:key, :value) in {...texts, ...changes}.entries) key: ?value,
    };

/// The bands that stand in the place of own ones of [kind] in [lang]: what
/// [template] has for it without them. That is the design of the default
/// language, for a proforma the invoice's, and else the standard.
ReportBands bandsInPlaceOf(
  InvoicePdfTemplate template,
  ReportKind kind,
  String lang, {
  required StandardBandsOf standardOf,
}) {
  final seen = withoutBandsOf(template, kind, lang).forLocale(lang);
  for (final id in kind.designedBy) {
    final bands = bandsOf(seen, reportKindById(id, reminderLevels: kMaxReminderLevels)!);
    if (bands.hasBands) return bands;
  }
  return standardOf(lang, kind.id);
}

/// [template] without the bands that [kind] has of its own in [lang].
InvoicePdfTemplate withoutBandsOf(InvoicePdfTemplate template, ReportKind kind, String lang) =>
    _withBandsIn(template, kind, lang, ReportBands.empty);

/// [template] with the [bands] of [kind] in the language [lang].
InvoicePdfTemplate _withBandsIn(InvoicePdfTemplate template, ReportKind kind, String lang, ReportBands bands) {
  if (lang.isEmpty) return withBands(template, kind, bands);
  final overlay = template.translations[lang];
  return overlay == null ? template : template.withTranslation(lang, withBands(overlay, kind, bands));
}

/// Whether [a] and [b] say the same in all four parts, blank lines around
/// them and spaces around a line aside: neither is printed.
bool sameBands(ReportBands a, ReportBands b) =>
    _asPrinted(a.header) == _asPrinted(b.header) &&
    _asPrinted(a.body) == _asPrinted(b.body) &&
    _asPrinted(a.footer) == _asPrinted(b.footer) &&
    _asPrinted(a.continuation) == _asPrinted(b.continuation);

/// The markup of one [band] without the spaces that its reader drops.
String _asPrinted(String band) => band.trim().split('\n').map((line) => line.trim()).join('\n');

/// [bands] as a document is printed with them: none when only the strip
/// of page 2 is left, because a strip alone would print empty pages
/// where the built-in layout, or the default language, belongs.
ReportBands bandsThatPrint(ReportBands bands) =>
    bandsWithStrip(bands, '').hasBands ? bands : ReportBands.empty;

/// [bands] with [strip] at the top of every page after the first.
ReportBands bandsWithStrip(ReportBands bands, String strip) => ReportBands(
      header: bands.header,
      body: bands.body,
      footer: bands.footer,
      continuation: strip,
    );
