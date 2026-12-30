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
  Future<LinkedAnswer> deliver(String invoiceId, String requestId, {String? businessId, bool ofSeveral = false}) async {
    const fn = 'deliver_linked_invoice_v1';
    const nothing = (state: LinkedDeliveryState.unanswered, business: '');
    final known = {'p_invoice_id': invoiceId, 'p_request_id': requestId};
    final answer = await callOrReleased<Object?>(
      _client,
      function: '$fn with a business',
      call: () => _client.rpc<Object?>(fn, params: {...known, 'p_business_id': ?businessId}),
      // that server would choose one of several by itself
      released: () async => ofSeveral ? null : await _client.rpc<Object?>(fn, params: known),
    );
    if (answer == null) return nothing;
    final r = JsonReader.of(answer, context: fn);
    if (r.string('state') == 'delivered') return (state: LinkedDeliveryState.delivered, business: '');
    return switch (r.string('reason')) {
      'no_link' => switch (r.stringOrNull('ended_with')) {
        final business? => (state: LinkedDeliveryState.ended, business: business),
        null => (state: LinkedDeliveryState.noLink, business: ''),
      },
      'no_purchases' => (state: LinkedDeliveryState.noPurchases, business: ''),
      'copy' => (state: LinkedDeliveryState.copy, business: ''),
      'choose' => (state: LinkedDeliveryState.choose, business: ''),
      'other_business' => (state: LinkedDeliveryState.otherBusiness, business: r.string('business')),
      // a reason of a newer server: not delivered, and no more is known
      _ => nothing,
    };
  }

  @override
  Future<Map<String, LinkedInvoiceDelivery>?> deliveriesOf(String workspaceId) async {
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
        if (JsonReader.of(row, context: fn) case final r) r.string('invoice_id'): LinkedInvoiceDelivery(
          r.dateTime('delivered_at'),
          businessId: r.stringOrNull('business_id'),
          business: r.stringOrNull('business') ?? '',
          became: switch (r.stringOrNull('state')) {
            'refused' => LinkedBecame.refused,
            'unopened' => LinkedBecame.unopened,
            null => null,
            // a word of a newer server says no more than this
            _ => LinkedBecame.handedOver,
          },
          refusedOn: DateTime.tryParse(r.stringOrNull('refused_on') ?? ''),
          refusedReason: r.stringOrNull('refused_reason') ?? '',
        ),
    };
  }
}
