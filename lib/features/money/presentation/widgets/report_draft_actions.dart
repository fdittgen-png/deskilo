// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the report editor knows about unsaved work: one draft per document and language with its undo history, the owner's
// texts, and the template all of it makes when it is saved. The state of the editor keeps the text fields and says so here
// as abstract members.
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/language_words.dart';
import '../../../../core/time/clock.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/save_designs.dart' show DesignChange, DesignEdit;
import '../../domain/design_part.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/report_kind.dart';
import '../../domain/report_template_assembly.dart';
import '../../providers/money_workspace_seam.dart' show WorkspaceFeature, currentWorkspaceProvider, enabledFeaturesSyncProvider;
import '../printed_design.dart';
import '../report_defaults.dart' show defaultBandsForDoc;
import '../report_edit_history.dart';
import 'invoice_template_sheet.dart' show ReportTemplateEditor;
import 'report_page_designer.dart';

/// The drafts of the report editor and every way they change.
mixin ReportDraftActions on ConsumerState<ReportTemplateEditor> {
  TextEditingController get editorHeader;
  TextEditingController get editorBody;
  TextEditingController get editorFooter;
  abstract GlobalKey<ReportPageDesignerState> editorDesignerKey;
  abstract bool editorDirty;
  abstract String editorDoc;
  abstract String editorLang;
  int get editorReminderLevels;
  abstract bool editorRestoring;
  void editorUpdate(VoidCallback fn);
  abstract int editorVisualEpoch;

  /// One draft and its history per [reportDraftKey], from the first look at it.
  final Map<String, ReportEditHistory> _histories = {};

  /// #880 — the owner's texts per language ('' = the default language),
  /// edited in the Texts panel; absent = untouched, read from the
  /// stored template.
  final Map<String, Map<String, String>> editorTextDrafts = {};

  /// Renewed when the texts change from outside their panel, so that it shows them.
  int editorTextsEpoch = 0;

  /// The kind of the document that is open.
  ReportKind get editorKind => reportKindById(editorDoc, reminderLevels: editorReminderLevels)!;

  /// The history of the document that is open, in the language that is edited.
  ReportEditHistory get editorHistory => _histories.putIfAbsent(
        reportDraftKey(editorLang, editorDoc),
        () => ReportEditHistory(editorStoredDraft(editorLang, editorDoc)),
      );

  /// The bands that stood in the place of own ones when the fields were filled last: what the fields show of a document
  /// without own bands.
  ReportBands _inPlace = ReportBands.empty;

  /// Whether a layout would print the open document if it had no bands of its own.
  bool _layoutInPlace = false;

  /// The designs as they were when the page opened. What somebody else stores meanwhile reaches the page as another
  /// `widget.initial`; compared with that one, a document nobody touched here would look like a change. A part changes
  /// only when the person was told of what is stored now and decided about it, or saved it.
  late InvoicePdfTemplate _openedWith = widget.initial;

  /// Whether the fields have been filled for the first time.
  bool _opened = false;

  /// The words of the language [lang]; the default language has the reader's.
  AppLocalizations _wordsOf(String lang) => lang.isEmpty ? context.l10n : wordsInMemory(lang);

  /// The words of the language that is edited.
  AppLocalizations get editorWords => _wordsOf(editorLang);

  /// The bands on the page as they stand, with the strip of page 2: what is shown and written to a file, whether they
  /// are the document's own or stand in their place.
  ReportBands get editorCurrentBands => bandsThatPrint(_onPage(editorHistory.current));

  /// Whether every band on the page is empty.
  bool get editorEmptied => !editorCurrentBands.hasBands;

  /// The open draft as it stands.
  ReportDraft get editorDraft => _typedInto(editorHistory.current);

  /// The bands as the fields give them back. The strip of page 2 has no field: it is that of [draft], or of the bands
  /// in its place as long as it has none of its own.
  ReportBands _onPage(ReportDraft draft) => ReportBands(
        header: editorHeader.text.trim(),
        body: editorBody.text.trim(),
        footer: editorFooter.text.trim(),
        continuation: _stripOf(draft),
      );

  /// The strip of page 2 that [draft] prints.
  String _stripOf(ReportDraft draft) => editorHasOwnBands(draft) || draft.bands.continuation.isNotEmpty
      ? draft.bands.continuation
      : _inPlace.continuation;

  /// [draft] with the bands on the page. Bands that say what would print without them are no bands of its own: a draft
  /// that has none stays as it is, one that had some is without them again. Picked ones stay where they stop a layout.
  ReportDraft _typedInto(ReportDraft draft) {
    final typed = _onPage(draft);
    if (!editorHasOwnBands(draft) && sameBands(typed, bandsWithStrip(_inPlace, typed.continuation))) return draft;
    final meant = draft.picked && _layoutInPlace;
    return draft.withBands(sameBands(typed, _inPlace) && !meant ? ReportBands.empty : typed);
  }

  /// Whether [draft] has bands of its own, rather than none or a strip of page 2 alone. The question before they are
  /// replaced and every line about them ask here.
  bool editorHasOwnBands(ReportDraft draft) => bandsThatPrint(draft.bands).hasBands;

  /// Whether [draft] of the open document has a layout of its own that can print it.
  bool editorHasOwnLayout(ReportDraft draft) =>
      draft.layout.isNotEmpty &&
      editorKind.takesLayout &&
      ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.reportLayouts);

  /// The draft of [doc] in [lang], unsaved edits included.
  ReportDraft editorDraftOf(String lang, String doc) =>
      _histories[reportDraftKey(lang, doc)]?.current ?? editorStoredDraft(lang, doc);

  /// What was stored for [doc] in [lang] when the page opened, with the bands as the fields give them back. Empty =
  /// nothing of its own.
  ReportDraft editorStoredDraft(String lang, String doc) {
    final template =
        lang.isEmpty ? _openedWith : _openedWith.translations[lang] ?? InvoicePdfTemplate.empty;
    // #864 — one registry answers this now. The switch this replaces
    // fell through to "then it must be a reminder", so an unknown id
    // silently edited level 1 instead of failing.
    final kind = reportKindById(doc, reminderLevels: editorReminderLevels);
    final bands = kind == null ? ReportBands.empty : bandsOf(template, kind);
    return ReportDraft(bands: _trimmed(bands), layout: template.layoutFor(doc) ?? '', picked: bands.hasBands);
  }

  /// [bands] without the blank lines around each of them, as the fields give them back.
  ReportBands _trimmed(ReportBands bands) => ReportBands(
        header: bands.header.trim(),
        body: bands.body.trim(),
        footer: bands.footer.trim(),
        continuation: bands.continuation,
      );

  /// The standard bands of a document in the words of a language. It holds the words of the reader, so that it can still
  /// be asked when the page is gone.
  StandardBandsOf get _standardOf {
    final reader = context.l10n;
    return (lang, doc) => defaultBandsForDoc(doc, lang.isEmpty ? reader : wordsInMemory(lang));
  }

  /// Whether a layout prints a document of the business, as its features are now. It can still be asked when the page is
  /// gone.
  LayoutPrints get _layoutPrints {
    final reader = context.l10n;
    final features = ref.read(enabledFeaturesSyncProvider);
    final countryCode = ref.read(currentWorkspaceProvider).value?.countryCode ?? '';
    return (template, kind, lang) =>
        printedDesignOf(template, kind.id,
            language: lang,
            features: features,
            countryCode: countryCode,
            l10n: lang.isEmpty ? reader : wordsInMemory(lang)) is LayoutDesign;
  }

  /// The layout the open document is printed with in the language that is edited, or null when its bands print. The
  /// template decides it, as it will when the document is printed.
  String? get editorLayoutOfDoc =>
      editorAssemble(editorReminderLevels).forLocale(editorLang).layoutFor(editorDoc);

  /// The owner's texts of [lang], unsaved edits included.
  Map<String, String> editorTextsFor(String lang) =>
      editorTextDrafts[lang] ?? _openedTextsOf(lang);

  /// The owner's texts of [lang] as they were when the page opened.
  Map<String, String> _openedTextsOf(String lang) =>
      (lang.isEmpty ? _openedWith : _openedWith.translations[lang])?.texts ?? const {};

  /// Takes over what the Texts panel says.
  void editorSetTexts(Map<String, String> texts) => editorUpdate(() {
        editorTextDrafts[editorLang] = texts;
        editorDirty = true;
        editorBumpEpoch();
      });

  /// Takes over texts that did not come from the Texts panel, and renews the panel when they are others.
  void _exchangeTexts(Map<String, String> texts) {
    if (mapEquals(texts, editorTextsFor(editorLang))) return;
    editorTextDrafts[editorLang] = texts;
    editorTextsEpoch++;
  }

  /// Makes the visual editors read the text fields again.
  void editorBumpEpoch() {
    editorVisualEpoch++;
    editorDesignerKey = GlobalKey<ReportPageDesignerState>();
  }

  /// #822 — every controller change lands in the history, where typing coalesces.
  void editorRecord() {
    if (editorRestoring) return;
    final before = editorHistory.length;
    editorHistory.push(editorDraft, at: ref.read(clockProvider).now());
    if (editorHistory.length != before) editorDirty = true;
    if (mounted) editorUpdate(() {});
  }

  /// Writes [draft] into the text fields without recording it. A draft without bands of its own shows the ones that
  /// stand in their place, as the other drafts have them now.
  void _fill(ReportDraft draft) {
    final template = editorAssemble(editorReminderLevels);
    _inPlace = _trimmed(bandsInPlaceOf(template, editorKind, editorLang, standardOf: _standardOf));
    _layoutInPlace = _layoutPrints(withoutBandsOf(template, editorKind, editorLang), editorKind, editorLang);
    final shown = editorHasOwnBands(draft) ? draft.bands : _inPlace;
    editorRestoring = true;
    editorHeader.text = shown.header;
    editorBody.text = shown.body;
    editorFooter.text = shown.footer;
    editorRestoring = false;
  }

  /// Fills the fields before they are drawn for the first time. It waits for the first build, because the standard bands
  /// need the words of the reader and the reminder levels of the business.
  void editorOpen() {
    if (_opened) return;
    _opened = true;
    _fill(editorHistory.current);
  }

  /// Writes [draft] into the text fields and draws them anew.
  void _show(ReportDraft draft) {
    _fill(draft);
    editorUpdate(editorBumpEpoch);
  }

  /// Makes [draft] the open one, as a step of its own, with the texts it brought.
  void editorStep(ReportDraft draft) {
    final earlier = editorHistory.current;
    _show(draft);
    // the bands as the fields give them back: the next key pressed must not look like a change of blank lines
    editorHistory.push(_typedInto(draft), at: ref.read(clockProvider).now(), step: true);
    if (!editorHistory.current.sameAs(earlier)) editorDirty = true;
    _exchangeTexts(draft.bringTexts(editorTextsFor(editorLang), earlier: earlier));
  }

  /// Replaces the bands of the open draft, its strip of page 2 included; its layout stays. With [ReportBands.empty] the
  /// document has none of its own any more.
  void editorApply(ReportBands bands) => editorStep(editorDraft.withBands(bands, picked: bands.hasBands));

  /// Replaces the bands of the open draft by those of a ready-made report. One that has no strip of page 2 leaves the
  /// strip that is there.
  void editorApplyPreset(ReportBands bands) => editorApply(
      bands.continuation.isEmpty ? bandsWithStrip(bands, editorCurrentBands.continuation) : bands);

  /// Takes the last change of the open draft back, its layout and the texts it brought included.
  void editorUndo() {
    if (!editorHistory.canUndo) return;
    final later = editorHistory.current;
    final draft = editorHistory.undo();
    _exchangeTexts(later.takeTextsBack(editorTextsFor(editorLang), earlier: draft));
    editorDirty = true;
    _show(draft);
  }

  /// Makes the change again that [editorUndo] took back.
  void editorRedo() {
    if (!editorHistory.canRedo) return;
    final earlier = editorHistory.current;
    final draft = editorHistory.redo();
    _exchangeTexts(draft.bringTexts(editorTextsFor(editorLang), earlier: earlier));
    editorDirty = true;
    _show(draft);
  }

  /// #822 — whether language [lang] has bands or a layout of its OWN for
  /// the current document (unsaved edits included).
  bool editorOverridden(String lang) {
    final draft = editorDraftOf(lang, editorDoc);
    return editorHasOwnBands(draft) || editorHasOwnLayout(draft);
  }

  /// Opens document [doc] in the same language; the draft that was open keeps its place.
  void editorSwitchDoc(String doc) {
    if (doc == editorDoc) return;
    editorDoc = doc;
    _show(editorHistory.current);
  }

  /// #496 — switch the edited template LANGUAGE, keeping the document.
  void editorSwitchLang(String lang) {
    if (lang == editorLang) return;
    editorLang = lang;
    _show(editorHistory.current);
  }

  /// The designs of the business as the page opened, with every unsaved edit folded in (#496).
  InvoicePdfTemplate editorAssemble(int maxLevels) => editorChange(maxLevels)(_openedWith);

  /// What was changed on this page, to be applied to the designs as they are stored: bands, layouts and texts, each only
  /// where it says something else than when the page opened. It holds all it needs, so the page may be left meanwhile.
  DesignChange editorChange(int maxLevels) {
    final (:bands, :layouts) = editorChanged(maxLevels);
    final texts = {
      for (final MapEntry(key: lang, value: draft) in editorTextDrafts.entries)
        if (textChanges(_openedTextsOf(lang), draft) case final changes when changes.isNotEmpty) lang: changes,
    };
    final shipped = ShippedDesigns(_standardOf, layoutPrints: _layoutPrints);
    return (stored) => assembleReportTemplate(
          stored: stored,
          drafts: bands,
          layoutDrafts: layouts,
          textDrafts: texts,
          shipped: shipped,
          reminderLevels: maxLevels,
        );
  }

  /// What was changed on this page with the parts it touches and what the page showed of them, for a save.
  DesignEdit editorEdit(int maxLevels) {
    final (:bands, :layouts) = editorChanged(maxLevels);
    return DesignEdit(
      opened: _openedWith,
      change: editorChange(maxLevels),
      parts: {
        for (final key in {...bands.keys, ...layouts.keys}) DesignPart.ofDraftKey(key),
        for (final MapEntry(key: lang, value: draft) in editorTextDrafts.entries)
          for (final key in textChanges(_openedTextsOf(lang), draft).keys) DesignPart.text(lang, key),
      },
    );
  }

  /// From now on [part] counts as seen as [stored], what somebody else made of it. The draft of this page stays, and
  /// the next save puts it over that version.
  void editorSaw(DesignPart part, Object? stored) => _openedWith = part.put(_openedWith, stored);

  /// Puts what [part] counts as seen as into the draft, as a step that can be undone. A text has no steps: its panel
  /// shows the other one.
  void editorTakeSeen(DesignPart part) {
    switch (part.sort) {
      case DesignPartSort.document:
        _histories
            .putIfAbsent(part.draftKey, () => ReportEditHistory(editorStoredDraft(part.lang, part.name)))
            .push(editorStoredDraft(part.lang, part.name), at: ref.read(clockProvider).now(), step: true);
      case DesignPartSort.text:
        final seen = part.of(_openedWith);
        editorTextDrafts[part.lang] = {
          for (final MapEntry(:key, :value) in editorTextsFor(part.lang).entries)
            if (key != part.name) key: value,
          if (seen is String) part.name: seen,
        };
        editorTextsEpoch++;
      case DesignPartSort.addressWindow:
        break; // another page moves it
    }
  }

  /// Everything on this page is stored now and counts as seen; the page goes on from there.
  void editorKeptOpen() {
    _openedWith = editorAssemble(editorReminderLevels);
    editorDirty = false;
  }

  /// Draws the open draft anew, after drafts were exchanged.
  void editorRedraw() => _show(editorHistory.current);

  /// The bands and the layouts by [reportDraftKey] that say something else than when the page opened; empty ones were
  /// taken away.
  ({Map<String, ReportBands> bands, Map<String, String> layouts}) editorChanged(int maxLevels) {
    final bands = <String, ReportBands>{};
    final layouts = <String, String>{};
    for (final lang in ['', ...reportTemplateLanguages]) {
      for (final kind in reportKinds(reminderLevels: maxLevels)) {
        final key = reportDraftKey(lang, kind.id);
        final draft = _histories[key]?.current;
        if (draft == null) continue;
        final opened = editorStoredDraft(lang, kind.id);
        if (!draft.hasBandsOf(opened)) bands[key] = bandsThatPrint(draft.bands);
        if (draft.layout != opened.layout) layouts[key] = draft.layout;
      }
    }
    return (bands: bands, layouts: layouts);
  }

  /// Opens document [doc] in the language [lang], where something is to be repaired. The drafts keep their place.
  void editorGoTo(String lang, String doc) {
    if (lang == editorLang && doc == editorDoc) return;
    editorLang = lang;
    editorDoc = doc;
    _show(editorHistory.current);
  }
}
