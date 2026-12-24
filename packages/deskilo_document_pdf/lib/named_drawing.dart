// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a host draws itself in a document somebody else designed: a design may place such a drawing by its name.
import 'package:deskilo_document_model/deskilo_document_model.dart';
import 'package:pdf/widgets.dart' as pw;

import 'layout_pdf.dart' show layoutImageNames;

/// A drawing the host adds to a document: an `<image>` of its [name] draws it
/// there; a design that names none gets it under its body.
class NamedDrawing extends pw.StatelessWidget {
  NamedDrawing(this.name, this.child);

  /// The name a design places it by, as it places a library picture.
  final String name;
  final pw.Widget child;

  @override
  pw.Widget build(pw.Context context) => child;
}

/// The drawings among [additions] that [document] places by name, and what is left to stand under its body.
({Map<String, NamedDrawing> placed, List<pw.Widget> under}) drawingsOf(
  LayoutDocument document,
  List<pw.Widget> additions,
) {
  final names = layoutImageNames(document);
  bool named(pw.Widget w) => w is NamedDrawing && names.contains(w.name);
  return (
    placed: {for (final w in additions.whereType<NamedDrawing>().where(named)) w.name: w},
    under: [...additions.where((w) => !named(w))],
  );
}
