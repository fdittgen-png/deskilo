// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/seen_saver.dart';
import '../../../core/data/server_names.dart';
import '../../../core/failure/saved_as_seen.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/report_template_repository.dart';
import 'report_image_read.dart';

/// #2591 C2 — the report template and image library, with their own
/// client. The bodies are the ones that lived in the money repository's
/// part file.
class SupabaseReportTemplateRepository implements ReportTemplateRepository {
  SupabaseReportTemplateRepository(this._client);

  final SupabaseClient _client;

  /// Sends a save under the same request id again while its answer is not known.
  late final _saver = SeenSaver(_client);

  @override
  Future<InvoicePdfTemplate> fetchInvoicePdfTemplate(String workspaceId) async {
    final row = await _client
        .from(ServerTable.workspaces)
        .select('invoice_pdf_template')
        .eq('id', workspaceId)
        .single();
    return InvoicePdfTemplate.fromJson(
      row['invoice_pdf_template'] as Map<String, dynamic>? ?? const {},
    );
  }

  @override
  Future<void> saveDesignParts(
    String workspaceId,
    SeenChanges changes, {
    required InvoicePdfTemplate whole,
  }) async {
    await _saver.save(
      'set_invoice_pdf_template_v2',
      record: {'p_workspace_id': workspaceId},
      changes: changes,
      released: () async {
        await setInvoicePdfTemplate(workspaceId, whole);
        return null;
      },
    );
  }

  @override
  Future<void> setInvoicePdfTemplate(
    String workspaceId,
    InvoicePdfTemplate template,
  ) async {
    // #982 — through the matrix (designDocuments), not the owner-only
    // row update.
    await _client.rpc<dynamic>(
      'set_invoice_pdf_template',
      params: {'p_workspace_id': workspaceId, 'p_template': template.toJson()},
    );
  }

  @override
  Future<List<String>> listReportImages(String workspaceId) async {
    // #488 — the report-image library lives beside the level backgrounds
    // in the private floor-plans bucket; the 0036 RLS (first path
    // segment = workspace) covers it member-read / owner-write, and who may
    // design the documents writes in this folder too (1351).
    final entries = await _client.storage
        .from(ServerBucket.floorPlans)
        .list(path: '$workspaceId/report');
    return [
      for (final entry in entries)
        if (entry.name.isNotEmpty) entry.name,
    ]..sort();
  }

  @override
  Future<Map<String, int>> reportImageWeights(String workspaceId) async {
    final entries = await _client.storage
        .from(ServerBucket.floorPlans)
        .list(path: '$workspaceId/report');
    return {
      for (final entry in entries)
        if (entry.name.isNotEmpty && entry.metadata?['size'] is num)
          entry.name: (entry.metadata!['size'] as num).toInt(),
    };
  }

  @override
  Future<void> uploadReportImage(
    String workspaceId, {
    required String name,
    required List<int> bytes,
    required String contentType,
  }) async {
    await writeReportImage(
      name,
      () => _client.storage
          .from(ServerBucket.floorPlans)
          .uploadBinary(
            '$workspaceId/report/$name',
            Uint8List.fromList(bytes),
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          ),
    );
  }

  @override
  Future<Uint8List?> fetchReportImage(String workspaceId, String name) =>
      readReportImage(
        name,
        () => _client.storage
            .from(ServerBucket.floorPlans)
            .download('$workspaceId/report/$name'),
      );
}
