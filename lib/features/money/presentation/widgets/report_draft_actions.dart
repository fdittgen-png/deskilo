// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the report editor knows about unsaved work: one draft per document and language with its undo history, the owner's
// texts, and the template all of it makes when it is saved. The state of the editor keeps the text fields and says so here
// as abstract members.
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/time/clock.dart';
import '../../domain/invoice_pdf_template.dart';
import '../../domain/report_kind.dart';
import '../../domain/report_template_assembly.dart';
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

  /// The bands of the open draft as it stands, with its strip of page 2: what is shown, printed and written to a file.
  ReportBands get editorCurrentBands => bandsThatPrint(editorDraft.bands);

  /// The open draft as it stands.
  ReportDraft get editorDraft => _typedInto(editorHistory.current);

  /// [draft] with the bands as the fields give them back. Its strip of page 2 has no field and stays.
  ReportDraft _typedInto(ReportDraft draft) => draft.withBands(ReportBands(
        header: editorHeader.text.trim(),
        body: editorBody.text.trim(),
        footer: editorFooter.text.trim(),
        continuation: draft.bands.continuation,
      ));

  /// The draft of [doc] in [lang], unsaved edits included.
  ReportDraft editorDraftOf(String lang, String doc) =>
      _histories[reportDraftKey(lang, doc)]?.current ?? editorStoredDraft(lang, doc);

  /// What is stored for [doc] in [lang], before any unsaved edit. In a language overlay, empty = inherits the default.
  ReportDraft editorStoredDraft(String lang, String doc) {
    final template =
        lang.isEmpty ? widget.initial : widget.initial.translations[lang] ?? InvoicePdfTemplate.empty;
    // #864 — one registry answers this now. The switch this replaces
    // fell through to "then it must be a reminder", so an unknown id
    // silently edited level 1 instead of failing.
    final kind = reportKindById(doc, reminderLevels: editorReminderLevels);
    return ReportDraft(
      bands: kind == null ? ReportBands.empty : bandsOf(template, kind),
      layout: template.layoutFor(doc) ?? '',
    );
  }

  /// The layout the open document is printed with in the language that is edited, or null when its bands print. The
  /// template decides it, as it will when the document is printed.
  String? get editorLayoutOfDoc =>
      editorAssemble(editorReminderLevels).forLocale(editorLang).layoutFor(editorDoc);

  /// The owner's texts of [lang], unsaved edits included.
  Map<String, String> editorTextsFor(String lang) =>
      editorTextDrafts[lang] ??
      (lang.isEmpty
          ? widget.initial.texts
          : widget.initial.translations[lang]?.texts ?? const {});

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

  /// Writes [draft] into the text fields without recording it.
  void _show(ReportDraft draft) {
    editorRestoring = true;
    editorHeader.text = draft.bands.header;
    editorBody.text = draft.bands.body;
    editorFooter.text = draft.bands.footer;
    editorRestoring = false;
    editorUpdate(editorBumpEpoch);
  }

  /// Makes [draft] the open one, as a step of its own, with the texts it brought.
  void editorStep(ReportDraft draft) {
    final earlier = editorHistory.current;
    _show(draft);
    // the bands as the fields give them back: the next key pressed must not look like a change of blank lines
    editorHistory.push(_typedInto(draft), at: ref.read(clockProvider).now(), step: true);
    editorDirty = true;
    _exchangeTexts(draft.bringTexts(editorTextsFor(editorLang), earlier: earlier));
  }

  /// Replaces the bands of the open draft, its strip of page 2 included; its layout stays.
  void editorApply(ReportBands bands) => editorStep(editorDraft.withBands(bands));

  /// Replaces the bands of the open draft by those of a ready-made report. One that has no strip of page 2 leaves the
  /// strip that is there.
  void editorApplyPreset(ReportBands bands) => editorApply(
      bands.continuation.isEmpty ? bandsWithStrip(bands, editorDraft.bands.continuation) : bands);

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
    return bandsThatPrint(draft.bands).hasBands || draft.layout.isNotEmpty;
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

  /// The full template with every unsaved edit folded in (#496). A draft that says what is stored is no edit.
  InvoicePdfTemplate editorAssemble(int maxLevels) {
    final edited = <String, ReportDraft>{};
    for (final lang in ['', ...reportTemplateLanguages]) {
      for (final kind in reportKinds(reminderLevels: maxLevels)) {
        final key = reportDraftKey(lang, kind.id);
        final draft = _histories[key]?.current;
        if (draft != null && !draft.sameAs(editorStoredDraft(lang, kind.id))) edited[key] = draft;
      }
    }
    return assembleReportTemplate(
      stored: widget.initial,
      drafts: {for (final entry in edited.entries) entry.key: bandsThatPrint(entry.value.bands)},
      layoutDrafts: {for (final entry in edited.entries) entry.key: entry.value.layout},
      textDrafts: editorTextDrafts,
      reminderLevels: maxLevels,
    );
  }
}
