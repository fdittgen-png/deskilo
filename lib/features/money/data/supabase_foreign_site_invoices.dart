// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../domain/foreign_site_invoices.dart';

/// The list as the server answers it (`invoices_from_foreign_sites_v1`).
class SupabaseForeignSiteInvoicesRepository implements ForeignSiteInvoicesRepository {
  const SupabaseForeignSiteInvoicesRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ForeignSiteInvoicePage?> fetchPage(String workspaceId, {String? before}) async {
    try {
      final answer = await _client.rpc<Map<String, dynamic>>(
        'invoices_from_foreign_sites_v1',
        params: {'p_workspace_id': workspaceId, 'p_before': ?before},
      );
      return ForeignSiteInvoicePage(
        total: answer['total'] as int? ?? 0,
        rows: [
          for (final row in (answer['rows'] as List? ?? const []).cast<Map<String, dynamic>>())
            ForeignSiteInvoice.fromRow(row),
        ],
        next: answer['next'] as String?,
      );
    } on PostgrestException catch (e) {
      // A server before this list, or a reader without the right: the notice stands without its button.
      if (e.code == PgCode.pgrstFunctionNotFound || e.code == DkCode.dkn01) return null;
      rethrow;
    }
  }
}
