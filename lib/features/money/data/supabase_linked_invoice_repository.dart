// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/released_call.dart';
import '../domain/linked_invoice_delivery.dart';

/// The deliveries to linked businesses, asked of the server.
class SupabaseLinkedInvoiceRepository implements LinkedInvoiceRepository {
  /// Asks through [_client], the client of the open business.
  const SupabaseLinkedInvoiceRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<LinkedDeliveryState> deliver(String invoiceId, String requestId) async {
    const fn = 'deliver_linked_invoice_v1';
    final answer = await _client.rpc<Object?>(fn, params: {'p_invoice_id': invoiceId, 'p_request_id': requestId});
    final r = JsonReader.of(answer, context: fn);
    if (r.string('state') == 'delivered') return LinkedDeliveryState.delivered;
    return switch (r.string('reason')) {
      'no_link' => LinkedDeliveryState.noLink,
      'no_purchases' => LinkedDeliveryState.noPurchases,
      'copy' => LinkedDeliveryState.copy,
      // a reason of a newer server: not delivered, and no more is known
      _ => LinkedDeliveryState.unanswered,
    };
  }

  @override
  Future<Map<String, DateTime>?> deliveriesOf(String workspaceId) async {
    const fn = 'invoice_link_deliveries_v1';
    final rows = await callOrReleased<Object?>(
      _client,
      function: fn,
      call: () => _client.rpc<Object?>(fn, params: {'p_workspace_id': workspaceId}),
      released: () async => null,
    );
    if (rows is! List<Object?>) return null;
    return {
      for (final row in rows)
        if (JsonReader.of(row, context: fn) case final r) r.string('invoice_id'): r.dateTime('delivered_at'),
    };
  }
}
