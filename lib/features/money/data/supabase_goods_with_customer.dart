// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/released_call.dart';
import '../domain/goods_with_customer.dart';

/// What is with a customer, from `goods_with_customer_v1`, and the draft of `draft_goods_again_v1`. A refusal reaches the
/// screen as it came, and only a server without the function answers null.
class SupabaseGoodsWithCustomer implements GoodsWithCustomerPort {
  SupabaseGoodsWithCustomer(this._client);

  final SupabaseClient _client;

  static const _list = 'goods_with_customer_v1';

  @override
  Future<List<GoodsWithCustomer>?> ofInvoice(String workspaceId, String invoiceId) =>
      _read({'p_workspace_id': workspaceId, 'p_invoice_id': invoiceId});

  @override
  Future<List<GoodsWithCustomer>?> ofCustomer(String workspaceId, String memberId) =>
      _read({'p_workspace_id': workspaceId, 'p_member_id': memberId});

  /// The list [params] ask for; null where the server has no such list.
  Future<List<GoodsWithCustomer>?> _read(Map<String, Object?> params) => callOrReleased(
    _client,
    function: _list,
    call: () async {
      final answer = await _client.rpc<Object?>(_list, params: params);
      final rows = answer is List ? answer : throw JsonShapeException(_list, '', 'List', '${answer.runtimeType}');
      return [for (final row in rows) _goods(JsonReader.of(row, context: _list))];
    },
    released: () async => null,
  );

  /// One line of the list.
  GoodsWithCustomer _goods(JsonReader r) => GoodsWithCustomer(
    invoiceId: r.string('invoice_id'),
    number: r.string('number'),
    lineId: r.string('line_id'),
    name: r.string('name'),
    quantity: r.string('quantity'),
    unit: r.stringOr('unit'),
    onDelivery: r.isTrue('on_delivery'),
    since: r.stringOrNull('since') == null ? null : r.dateTime('since'),
    movements: [
      for (final m in r.list('movements')) JsonReader.of(m, context: '$_list.movements').string('movement_id'),
    ],
  );

  @override
  Future<Map<String, Object?>> draftAgain(String workspaceId, String invoiceId) async {
    final id = await _client.rpc<Object?>(
      'draft_goods_again_v1',
      params: {'p_workspace_id': workspaceId, 'p_invoice_id': invoiceId},
    );
    final row = await _client
        .from('standalone_invoice_drafts')
        .select('id, revision, lines, subject_member_id, service_date, due_on, buyer_reference, purchase_order')
        .eq('workspace_id', workspaceId)
        .eq('id', '$id')
        .single();
    return {
      'draft_id': row['id'],
      'revision': row['revision'],
      'lines': row['lines'],
      'customer': row['subject_member_id'],
      'day': row['service_date'],
      'due': row['due_on'],
      'reference': row['buyer_reference'] ?? '',
      'order': row['purchase_order'] ?? '',
    };
  }
}
