// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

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

  @override
  Future<void> setInvoicePdfTemplate(
    String workspaceId,
    InvoicePdfTemplate template,
  ) async {
    if (!_words(_m.pdfTemplate).containsAll(_words(template))) {
      _m.functions?.require(WorkspaceFeature.invoicePdfTemplate, workspaceId,
          oneOf: const [WorkspacePermission.designDocuments]);
    }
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
