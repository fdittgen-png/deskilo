// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import '../../../core/failure/saved_as_seen.dart';
import 'invoice_pdf_template.dart';

// a save names its parts by the ids of these
export 'design_part.dart' show DesignPart, withChangedParts;

/// #2591 C2 — the report template and the image library it references:
/// what the preview, the editor and the PDF renderer read and what the
/// editor writes. Nothing here touches invoices, payments or VAT, so the
/// document-package extraction (#2592) consumes this and nothing wider.
abstract interface class ReportTemplateRepository {
  /// The workspace's invoice-PDF template (#454, 0088); empty when the
  /// column holds no keys.
  Future<InvoicePdfTemplate> fetchInvoicePdfTemplate(String workspaceId);

  /// Stores the parts [changes] names, by the id of each DesignPart, all of
  /// them or none, and leaves the rest of the designs as it is. When one is no
  /// longer what was shown a ValuesChangedMeanwhile names it and nothing is
  /// stored. The same right as [setInvoicePdfTemplate]; a server from before
  /// this save gets [whole], the designs with these parts, the way of then.
  Future<void> saveDesignParts(
    String workspaceId,
    SeenChanges changes, {
    required InvoicePdfTemplate whole,
  });

  /// Replaces the invoice-PDF template wholesale, through the
  /// `designDocuments` matrix on the server (#982): the save of the apps
  /// released before [saveDesignParts].
  Future<void> setInvoicePdfTemplate(
    String workspaceId,
    InvoicePdfTemplate template,
  );

  /// The workspace's report-image library (#488): file names stored
  /// under `<workspace>/report/` in the floor-plans bucket — the logo,
  /// stamps, signature scans the templates reference with `![name]`.
  Future<List<String>> listReportImages(String workspaceId);

  /// What each library image weighs in bytes, by name (#3984): the storage
  /// listing's own metadata, so the stored pictures over the weight are found
  /// without downloading them. A name with no size is left out.
  Future<Map<String, int>> reportImageWeights(String workspaceId);

  /// Adds or replaces a library image: for the owner and for who may design the
  /// documents (the bucket's own rules). Anybody else is refused with a
  /// `ReportImageFailure` of the kind `forbidden`.
  Future<void> uploadReportImage(
    String workspaceId, {
    required String name,
    required List<int> bytes,
    required String contentType,
  });

  /// Image bytes; null ONLY if absent, else a failed read throws (#2586).
  Future<Uint8List?> fetchReportImage(String workspaceId, String name);
}
