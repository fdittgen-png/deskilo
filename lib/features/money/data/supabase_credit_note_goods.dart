// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/released_call.dart';
import '../domain/credit_note_goods.dart';

/// What a credit note brought in, from `credit_note_goods_v1`. A refusal reaches the screen as it came, and only a server
/// without the function answers null.
class SupabaseCreditNoteGoods implements CreditNoteGoodsPort {
  SupabaseCreditNoteGoods(this._client);

  final SupabaseClient _client;

  static const _list = 'credit_note_goods_v1';

  @override
  Future<List<GoodsOfCreditNote>?> ofCreditNote(String workspaceId, String creditNoteId) => callOrReleased(
    _client,
    function: _list,
    call: () async {
      final answer = await _client.rpc<Object?>(
        _list,
        params: {'p_workspace_id': workspaceId, 'p_invoice_id': creditNoteId},
      );
      final rows = answer is List ? answer : throw JsonShapeException(_list, '', 'List', '${answer.runtimeType}');
      return [for (final row in rows) _goods(JsonReader.of(row, context: _list))];
    },
    released: () async => null,
  );

  /// One line of the list.
  GoodsOfCreditNote _goods(JsonReader r) => GoodsOfCreditNote(
    lineId: r.string('line_id'),
    name: r.string('name'),
    quantity: r.string('quantity'),
    unit: r.stringOr('unit'),
    place: r.stringOr('place'),
    mayGoAgain: r.isTrue('may_go_again'),
    closedOrder: r.stringOrNull('closed_order'),
  );
}
