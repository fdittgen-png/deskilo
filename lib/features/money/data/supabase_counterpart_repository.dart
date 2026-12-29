// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/released_call.dart';
import '../domain/counterpart.dart';

/// The shared orders of linked businesses, asked of the server. A refusal reaches the caller as the server gave it.
class SupabaseCounterpartRepository implements CounterpartRepository {
  /// Asks through [_client], the client of the open business.
  const SupabaseCounterpartRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Counterpart>?> of(String workspaceId) async {
    const fn = 'counterparts_v1';
    final rows = await callOrReleased<Object?>(
      _client,
      function: fn,
      call: () => _client.rpc<Object?>(fn, params: {'p_workspace_id': workspaceId}),
      released: () async => null,
    );
    if (rows is! List<Object?>) return null;
    return [for (final row in rows) Counterpart.fromJson(row)];
  }

  @override
  Future<void> propose(
    String workspaceId,
    CounterpartKind kind,
    String documentId, {
    required String partnerId,
    required int revision,
    required String requestId,
  }) => _client.rpc<Object?>(
    'propose_counterpart_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_kind': kind.wire,
      'p_document_id': documentId,
      'p_partner_id': partnerId,
      'p_revision': revision,
      'p_request_id': requestId,
    },
  );

  @override
  Future<MadeCounterpart> accept(
    String workspaceId,
    String id, {
    required int version,
    required String requestId,
  }) async {
    const fn = 'accept_counterpart_v1';
    final answer = await _client.rpc<Object?>(
      fn,
      params: {'p_workspace_id': workspaceId, 'p_id': id, 'p_version': version, 'p_request_id': requestId},
    );
    final r = JsonReader.of(answer, context: fn);
    return (kind: CounterpartKind.of(r.string('kind')), documentId: r.string('document_id'));
  }

  @override
  Future<void> refuse(
    String workspaceId,
    String id, {
    required int version,
    required String reason,
    required String requestId,
  }) => _client.rpc<Object?>(
    'refuse_counterpart_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_id': id,
      'p_version': version,
      'p_reason': reason,
      'p_request_id': requestId,
    },
  );

  @override
  Future<AddedItem> addItem(
    String workspaceId,
    String id,
    String lineId, {
    required int version,
    required String requestId,
  }) async {
    const fn = 'add_counterpart_item_v1';
    final answer = await _client.rpc<Object?>(
      fn,
      params: {
        'p_workspace_id': workspaceId,
        'p_id': id,
        'p_version': version,
        'p_line_id': lineId,
        'p_request_id': requestId,
      },
    );
    final r = JsonReader.of(answer, context: fn);
    return (
      itemId: r.string('item_id'),
      nextOrderFindsIt: r.stringOr('next_order') == 'mapped',
      orderLine: AddedOrderLine.of(r.stringOrNull('order_line')),
    );
  }

  @override
  Future<void> acceptChange(String workspaceId, CounterpartAsk ask, {required String requestId}) =>
      _client.rpc<Object?>(
        'accept_counterpart_change_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_change_id': ask.id,
          'p_number': ask.number,
          'p_request_id': requestId,
        },
      );

  @override
  Future<void> refuseChange(
    String workspaceId,
    CounterpartAsk ask, {
    required String reason,
    required String requestId,
  }) => _client.rpc<Object?>(
    'refuse_counterpart_change_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_change_id': ask.id,
      'p_number': ask.number,
      'p_reason': reason,
      'p_request_id': requestId,
    },
  );

  @override
  Future<void> wish(
    String workspaceId,
    String id, {
    required int revision,
    required List<CounterpartWish> lines,
    required DateTime? wantedOn,
    required String requestId,
  }) => _client.rpc<Object?>(
    'change_counterpart_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_id': id,
      'p_revision': revision,
      'p_lines': [for (final l in lines) _wishJson(l)],
      'p_wanted_on': wantedOn == null ? null : isoDay(wantedOn),
      'p_request_id': requestId,
    },
  );

  /// The line [l] as the server reads it: one of the order by its id, a new one by its words.
  static Map<String, Object?> _wishJson(CounterpartWish l) => switch (l.id) {
    final id? => {'id': id, 'quantity': '${l.quantity}'},
    null => {
      'description': l.description,
      'quantity': '${l.quantity}',
      if (l.unit.isNotEmpty) 'unit': l.unit,
      if (l.articleCode.isNotEmpty) 'article_code': l.articleCode,
    },
  };

  @override
  Future<void> takeTheirs(String workspaceId, String id, {required String digest, required String requestId}) =>
      _client.rpc<Object?>(
        'take_counterpart_v1',
        params: {'p_workspace_id': workspaceId, 'p_id': id, 'p_digest': digest, 'p_request_id': requestId},
      );

  @override
  Future<void> sendMine(String workspaceId, String id, {required String requestId}) => _client.rpc<Object?>(
    'send_counterpart_v1',
    params: {'p_workspace_id': workspaceId, 'p_id': id, 'p_request_id': requestId},
  );

  @override
  Future<LinkAutoAccept?> setAutoAccept(
    String workspaceId,
    String linkId, {
    required bool on,
    required String requestId,
  }) async {
    const fn = 'set_counterpart_auto_v1';
    final answer = await _client.rpc<Object?>(
      fn,
      params: {'p_workspace_id': workspaceId, 'p_link_id': linkId, 'p_on': on, 'p_request_id': requestId},
    );
    return LinkAutoAccept.of(JsonReader.of(answer, context: fn));
  }

  @override
  Future<void> setAutoLimit(String workspaceId, String linkId, LinkAutoLimit limit, {required String requestId}) =>
      _client.rpc<Object?>(
        'set_counterpart_limit_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_link_id': linkId,
          'p_percent': limit.percent,
          'p_cents': limit.cents,
          'p_request_id': requestId,
        },
      );

  @override
  Future<void> confirmAutoLimit(String workspaceId, String linkId, {required String requestId}) => _client.rpc<Object?>(
    'confirm_counterpart_limit_v1',
    params: {'p_workspace_id': workspaceId, 'p_link_id': linkId, 'p_request_id': requestId},
  );
}
