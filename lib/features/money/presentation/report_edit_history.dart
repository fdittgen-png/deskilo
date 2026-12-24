// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_document_editor/deskilo_document_editor.dart';
import 'package:flutter/foundation.dart';

import '../domain/invoice_pdf_template.dart';

/// One text that a file brought: what stood there before (null when there was no such text) and what the file says.
typedef ImportedText = ({String? before, String after});

/// What is edited of one document in one language: its bands with the strip of page 2, its layout and the texts that
/// imports brought along.
@immutable
class ReportDraft {
  const ReportDraft({this.bands = ReportBands.empty, this.layout = '', this.texts = const {}, this.picked = false});

  final ReportBands bands;

  /// Whether the bands were chosen as a whole, from the ready-made reports or a file, or were stored like this. Then
  /// they may say the same as the standard and still be meant: they stop the standard letter. Bands that were only typed
  /// back to the standard are not.
  final bool picked;

  /// The layout this language has of its own; '' when it has none.
  final String layout;

  /// The owner's texts by key that imported layouts brought, so that taking an import back takes them back too.
  final Map<String, ImportedText> texts;

  /// This draft with other [bands], [picked] as a whole or, without a word about it, as those before them were.
  ReportDraft withBands(ReportBands bands, {bool? picked}) =>
      ReportDraft(bands: bands, layout: layout, texts: texts, picked: picked ?? this.picked);

  /// This draft with [layout] from a file or, with '', without one. [brought] are the texts of the file, which come over
  /// the [present] ones of the language.
  ReportDraft withLayout(
    String layout, {
    Map<String, String> brought = const {},
    Map<String, String> present = const {},
  }) => ReportDraft(
    bands: bands,
    picked: picked,
    layout: layout,
    texts: {
      ...texts,
      for (final MapEntry(:key, :value) in brought.entries)
        if (present[key] != value) key: (before: present[key], after: value),
    },
  );

  /// [present], the texts of the language, with those this draft brought since the [earlier] one. A text somebody has
  /// changed since then stays.
  Map<String, String> bringTexts(Map<String, String> present, {required ReportDraft earlier}) =>
      _exchange(present, earlier, (text) => (from: text.before, to: text.after));

  /// [present] without the texts this draft brought since the [earlier] one: each is again what it was, unless somebody
  /// has changed it since.
  Map<String, String> takeTextsBack(Map<String, String> present, {required ReportDraft earlier}) =>
      _exchange(present, earlier, (text) => (from: text.after, to: text.before));

  /// [present] with every text that this draft has and [earlier] has not, exchanged as [way] says.
  Map<String, String> _exchange(
    Map<String, String> present,
    ReportDraft earlier,
    ({String? from, String? to}) Function(ImportedText text) way,
  ) {
    final next = {...present};
    for (final MapEntry(:key, :value) in texts.entries) {
      if (earlier.texts[key] == value) continue;
      final (:from, :to) = way(value);
      if (next[key] != from) continue;
      if (to == null) {
        next.remove(key);
      } else {
        next[key] = to;
      }
    }
    return next;
  }

  /// Whether the bands of [other] say the same, letter by letter.
  bool hasBandsOf(ReportDraft other) =>
      bands.header == other.bands.header &&
      bands.body == other.bands.body &&
      bands.footer == other.bands.footer &&
      bands.continuation == other.bands.continuation;

  /// Whether [other] says the same in every part. How its bands came about is no part of it.
  bool sameAs(ReportDraft other) =>
      hasBandsOf(other) &&
      layout == other.layout &&
      mapEquals(texts, other.texts);
}

/// #822 - undo / redo over the draft of ONE document in one language: the
/// editor package's linear history, told what the same draft is. Typing
/// coalesces; a structural change (a preset, a reset, a file, a move) is
/// always its own step.
class ReportEditHistory extends EditHistory<ReportDraft> {
  ReportEditHistory(super.initial) : super(same: _same);

  static bool _same(ReportDraft a, ReportDraft b) => a.sameAs(b);
}
