// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The configured price of a quotation or an order line over the RPC of 1262. A failed read passes through untouched:
// the editor says it, and never takes it for a line without a configured price.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/line_price.dart';

/// Asks the server, which alone chooses the price.
class SupabaseLinePriceReader implements LinePriceReader {
  const SupabaseLinePriceReader(this._client);

  final SupabaseClient _client;

  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async =>
      ConfiguredLinePrice.fromJson(
        await _client.rpc<Object?>(
          'order_line_price_v1',
          params: {
            'p_workspace_id': workspaceId,
            'p_member_id': question.memberId,
            'p_item_id': question.itemId,
            'p_variant_id': question.variantId,
            'p_unit': question.unit,
            // a quantity still being typed is no number yet: it is left out, since it changes no price
            'p_quantity': num.tryParse(question.quantity ?? ''),
            'p_on_date': question.onDate == null ? null : isoDay(question.onDate!),
            'p_currency': question.currency,
            // named only when there is one, so a quotation asks a server without order discounts as before
            'p_discount_percent': ?switch (question.orderDiscount) {
              final percent? => num.parse(percent),
              null => null,
            },
          },
        ),
      );
}
