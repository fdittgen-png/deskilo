// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_document_model/layout_model.dart';

/// Every image name a document references, so a caller can fetch them
/// from the library before rendering — the same contract as the bands'
/// `reportImageRefs`.
Set<String> layoutImageNames(LayoutDocument document) {
  final names = <String>{};
  void walk(List<LayoutElement> elements) {
    for (final el in elements) {
      switch (el) {
        case LayoutImage(:final name):
          names.add(name);
        case LayoutBox(:final children):
          walk(children);
        case LayoutColumns(:final columns):
          columns.forEach(walk);
        case LayoutText() ||
              LayoutRule() ||
              LayoutSpacer() ||
              LayoutTable() ||
              LayoutMarkup():
          break;
      }
    }
  }

  for (final zone in [
    document.header,
    document.continuation,
    document.body,
    document.footer,
  ]) {
    walk(zone.children);
  }
  return names;
}
