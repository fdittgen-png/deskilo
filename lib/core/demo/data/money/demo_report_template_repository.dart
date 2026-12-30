// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:deskilo/core/failure/saved_as_seen.dart';
import 'package:deskilo/features/money/domain/design_part.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_template_repository.dart';

import '../demo_money.dart';
import '../demo_workspace_domain.dart';

/// #2591 — the demo's report template and the image library, answered from
/// one space's in-memory money store ([DemoMoney]); every other port
/// of that space reads and writes the same store.
class DemoReportTemplates implements ReportTemplateRepository {
  DemoReportTemplates(this._m);

  final DemoMoney _m;

  @override
  Future<InvoicePdfTemplate> fetchInvoicePdfTemplate(
    String workspaceId,
  ) async => _m.pdfTemplate;

  /// Every text [template] holds, in whichever document or language. The place of the address stands beside them and is
  /// written by another page.
  static Set<String> _words(InvoicePdfTemplate template) {
    Iterable<String> within(Object? value) => switch (value) {
      final String text when text.isNotEmpty => [text],
      final Map<Object?, Object?> map => map.values.expand(within),
      final List<Object?> list => list.expand(within),
      _ => const [],
    };
    return within({...template.toJson()}..remove(InvoicePdfTemplate.keyAddressWindow)).toSet();
  }

  /// As the server does it: a part that is no longer what was shown refuses the save, and the check of the function is
  /// asked about the designs that would be stored.
  @override
  Future<void> saveDesignParts(
    String workspaceId,
    SeenChanges changes, {
    required InvoicePdfTemplate whole,
  }) async {
    final stored = await fetchInvoicePdfTemplate(workspaceId);
    changes.refuseMoved(
      {for (final id in changes.changed.keys) id: DesignPart.fromId(id)?.of(stored)},
      compared: (_, value) => DesignPart.compared(value),
      notes: _m.designNotes,
    );
    await setInvoicePdfTemplate(workspaceId, withChangedParts(stored, changes));
  }

  @override
  Future<void> setInvoicePdfTemplate(
    String workspaceId,
    InvoicePdfTemplate template,
  ) async {
    if (!_words(_m.pdfTemplate).containsAll(_words(template))) {
      _m.functions?.require(WorkspaceFeature.invoicePdfTemplate, workspaceId,
          oneOf: const [WorkspacePermission.designDocuments]);
    }
    // whoever is noted for a part that says something else now did not write it
    _m.designNotes.removeWhere((id, _) {
      final part = DesignPart.fromId(id);
      return DesignPart.compared(part?.of(_m.pdfTemplate)) != DesignPart.compared(part?.of(template));
    });
    _m.pdfTemplate = template;
  }

  @override
  Future<List<String>> listReportImages(String workspaceId) async =>
      _m.reportImages.keys.toList()..sort();

  @override
  Future<Map<String, int>> reportImageWeights(String workspaceId) async => {
    for (final e in _m.reportImages.entries) e.key: e.value.length,
  };

  @override
  Future<void> uploadReportImage(
    String workspaceId, {
    required String name,
    required List<int> bytes,
    required String contentType,
  }) async {
    _m.reportImages[name] = bytes;
  }

  @override
  Future<Uint8List?> fetchReportImage(String workspaceId, String name) async =>
      _m.reportImages[name] == null
      ? null
      : Uint8List.fromList(_m.reportImages[name]!);
}
