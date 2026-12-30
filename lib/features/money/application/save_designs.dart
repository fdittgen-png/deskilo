// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one place that writes the designs of a business's documents. They are
// one stored value; a save names the parts it changes and what the page showed
// of them, and leaves everything else to whoever is working on it.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/failure/saved_as_seen.dart';
import '../domain/design_part.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/report_template_repository.dart';
import '../providers/money_queries_providers.dart';

part 'save_designs.g.dart';

/// What a person changed: makes of the designs it is given the ones to store,
/// and touches nothing else in them.
typedef DesignChange = InvoicePdfTemplate Function(InvoicePdfTemplate stored);

/// The changes of one page: which [parts] it touches, the designs the page
/// showed ([opened]), and the [change] itself.
class DesignEdit {
  const DesignEdit({required this.opened, required this.parts, required this.change});

  final InvoicePdfTemplate opened;
  final Set<DesignPart> parts;
  final DesignChange change;
}

/// Writes changed parts of the designs, each only while it is still what the
/// page showed.
class SaveDesigns {
  const SaveDesigns(this._templates);
  final ReportTemplateRepository _templates;

  /// Stores what [edit] makes of the parts it touches. Everything else is as
  /// it is stored now, also for a change that looks at it: a design is
  /// compared with what stands in its place now. A part that says what the page
  /// showed, or what is stored already, is not written, and with none left
  /// nothing is sent.
  ///
  /// Throws a ValuesChangedMeanwhile that names the parts somebody else changed
  /// since the page showed them; then nothing is stored. When the designs
  /// cannot be read nothing is stored either; it throws whatever the
  /// repository throws.
  Future<void> call(String workspaceId, DesignEdit edit) async {
    final stored = await _templates.fetchInvoicePdfTemplate(workspaceId);
    // a part is written as the page has it, never half of it over half of what somebody else made of it
    var ground = stored;
    for (final part in edit.parts) {
      ground = part.put(ground, part.of(edit.opened));
    }
    final next = edit.change(ground);
    final changed = [
      for (final part in edit.parts)
        if (!_same(part.of(next), part.of(edit.opened)) && !_same(part.of(next), part.of(stored))) part,
    ];
    if (changed.isEmpty) return;
    final changes = SeenChanges(
      seen: {for (final part in changed) part.id: part.of(edit.opened)},
      changed: {for (final part in changed) part.id: part.of(next)},
    );
    await _templates.saveDesignParts(workspaceId, changes, whole: withChangedParts(stored, changes));
  }

  /// Whether [a] and [b] need no save between them. A text that was made and
  /// says nothing yet is something else than none.
  static bool _same(Object? a, Object? b) =>
      DesignPart.compared(a) == DesignPart.compared(b) && (a is String) == (b is String);
}

/// The write every page uses that changes a design.
@riverpod
SaveDesigns saveDesigns(Ref ref) => SaveDesigns(ref.watch(reportTemplateRepositoryProvider));
