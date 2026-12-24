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
/// the address window, overlays in languages the editor does not offer,
/// and each document's continuation strip (#872), which the band
/// editors do not show and therefore never change.
///
/// [drafts] are band edits and [layoutDrafts] layouts by [reportDraftKey],
/// '' removing the layout of that language; [textDrafts] the owner's
/// texts by language, '' being the default language.
InvoicePdfTemplate assembleReportTemplate({
  required InvoicePdfTemplate stored,
  required Map<String, ReportBands> drafts,
  Map<String, String> layoutDrafts = const {},
  Map<String, Map<String, String>> textDrafts = const {},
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
      if (draft == null) continue;
      final kept = bandsOf(next, kind).continuation;
      next = withBands(next, kind,
          draft.continuation.isEmpty ? bandsWithStrip(draft, kept) : draft);
    }
    return next;
  }

  var template = fold(stored, '');
  final defaultTexts = textDrafts[''];
  if (defaultTexts != null) template = template.copyWith(texts: defaultTexts);
  for (final lang in reportTemplateLanguages) {
    final edited = [...drafts.keys, ...layoutDrafts.keys].any((key) => key.startsWith('$lang|'));
    final texts = textDrafts[lang];
    if (!edited && texts == null) continue;
    var overlay = fold(stored.translations[lang] ?? InvoicePdfTemplate.empty, lang);
    if (texts != null) overlay = overlay.copyWith(texts: texts);
    template = template.withTranslation(lang, overlay);
  }
  return template;
}

/// [bands] with [strip] at the top of every page after the first.
ReportBands bandsWithStrip(ReportBands bands, String strip) => ReportBands(
      header: bands.header,
      body: bands.body,
      footer: bands.footer,
      continuation: strip,
    );
