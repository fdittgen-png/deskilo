// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app asks for the payments on orders without a document, and how it reads each reason.
import 'package:deskilo/features/money/data/supabase_order_payments_left_out.dart';
import 'package:deskilo/features/money/domain/order_deposit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/order_deposit_server.dart';

/// One row as the server answers it.
Map<String, Object?> _row(String reason, {Object? missing, bool earlier = false}) => {
  'order_id': 'o-1',
  'order_reference': 'SO-7',
  'payment_id': 'p-$reason',
  'customer': 'Atelier Lumi',
  'day': '2026-05-04',
  'amount_cents': 30000,
  'currency': 'EUR',
  'reason': reason,
  'missing': missing,
  'earlier': earlier,
};

void main() {
  final may = (workspaceId: 'w', from: DateTime(2026, 5), to: DateTime(2026, 5, 31));

  test('asks for the period by its days and reads every reason', () async {
    final server = OrderDepositServer();
    server.answers['order_payments_left_out_v1'] = (_) => (
      200,
      [
        _row('country', earlier: true),
        _row('switched_off'),
        _row('missing', missing: ['buyer_address']),
        _row('part_used'),
        _row('not_made'),
        _row('a_newer_word'),
      ],
    );
    final rows = await SupabaseOrderPaymentsLeftOut(server.client).read(may);
    expect(server.sent('order_payments_left_out_v1').single, {
      'p_workspace_id': 'w',
      'p_start': '2026-05-01',
      'p_end': '2026-05-31',
    });
    expect([for (final r in rows) (r.reason, r.canBeMade)], [
      (NoDepositReason.country, false),
      (NoDepositReason.switchedOff, false),
      (NoDepositReason.missing, true),
      (NoDepositReason.partUsed, false),
      (NoDepositReason.notMade, true),
      (NoDepositReason.unknown, false),
    ]);
    final first = rows.first;
    expect((first.orderId, first.orderReference, first.paymentId, first.customer), ('o-1', 'SO-7', 'p-country', 'Atelier Lumi'));
    expect((first.day, first.amountMinor, first.currency, first.earlier), (DateTime(2026, 5, 4), 30000, 'EUR', true));
    expect(rows[2].missing, ['buyer_address']);
    expect(rows[2].earlier, isFalse);
  });

  test('a list that could not be read is an error, never an empty one', () async {
    final server = OrderDepositServer();
    server.answers['order_payments_left_out_v1'] = (_) => (500, {'message': 'no'});
    await expectLater(SupabaseOrderPaymentsLeftOut(server.client).read(may), throwsA(anything));
  });
}
