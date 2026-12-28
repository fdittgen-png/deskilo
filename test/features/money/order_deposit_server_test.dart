// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app sends the server about the deposits of an order, and the words of each refusal: the names of the commands,
// their parameters, the VAT that is sent only when a deposit invoice was shown.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/data/supabase_customer_order_repository.dart';
import 'package:deskilo/features/money/data/supabase_quote_deposits.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/order_deposit_server.dart';

final _en = AppLocalizationsEn();

/// 300.00 by bank transfer, with the VAT that was shown.
OrderPaymentInput _input({int? vat}) => OrderPaymentInput(
  amountMinor: 30000,
  method: PaymentMethod.bankTransfer,
  paidOn: DateTime(2026, 12, 20),
  depositVatMinor: vat,
);

/// The words the page says for what [command] is refused for.
Future<String> _refused(Future<Object?> Function() command) async {
  try {
    await command();
  } on OrderRefusal catch (refusal) {
    return orderRefusalText(_en, refusal, format: const AppFormat(locale: 'en', currencyCode: 'EUR'));
  }
  return fail('the command was not refused');
}

void main() {
  late OrderDepositServer server;
  late SupabaseCustomerOrderRepository orders;
  setUp(() {
    server = OrderDepositServer();
    orders = SupabaseCustomerOrderRepository(server.client);
  });

  test('a payment sends the VAT that was shown, and names no VAT where no deposit invoice was', () async {
    server.answers['record_order_payment_v1'] = (_) => (200, 'event-1');
    expect(await orders.recordPayment('w', 'o-1', input: _input(vat: 5000), requestId: 'r-1'), 'event-1');
    await orders.recordPayment('w', 'o-1', input: _input(), requestId: 'r-2');
    const without = {
      'p_workspace_id': 'w',
      'p_order_id': 'o-1',
      'p_amount_cents': 30000,
      'p_method': 'bank_transfer',
      'p_paid_on': '2026-12-20',
      'p_note': '',
    };
    expect(server.sent('record_order_payment_v1'), [
      {...without, 'p_request_id': 'r-1', 'p_deposit_vat_minor': 5000},
      {...without, 'p_request_id': 'r-2'},
    ]);
  });

  test('what a payment makes is asked, and the invoice of a recorded one is made, by the order', () async {
    server.answers
      ..['order_payment_deposit_v1'] = ((_) => (200, {'state': 'made', 'vat_minor': 5000}))
      ..['make_order_deposit_v1'] = ((_) => (200, {'state': 'missing', 'missing': ['buyer_address']}));
    final asked = await orders.paymentDeposit('w', 'o-1', amountMinor: 30000, paidOn: DateTime(2026, 11, 18));
    expect((asked.state, asked.vatMinor), (PaymentDepositState.made, 5000));
    final made = await orders.makeDeposit('w', 'o-1', paymentId: 'p-1');
    expect(made.state, PaymentDepositState.missing);
    expect(made.missing, ['buyer_address']);
    const order = {'p_workspace_id': 'w', 'p_order_id': 'o-1'};
    expect(server.sent('order_payment_deposit_v1').single, {...order, 'p_amount_minor': 30000, 'p_paid_on': '2026-11-18'});
    expect(server.sent('make_order_deposit_v1').single, {...order, 'p_payment_id': 'p-1'});
  });

  test('a deposit asked of an order goes to the two commands of an order, a share or an amount', () async {
    final deposits = SupabaseQuoteDeposits.ofOrder(server.client);
    for (final ask in const [DepositShare(30), DepositAmount(30000)]) {
      await expectLater(deposits.prepare('w', 'o-1', ask: ask, dueOn: DateTime(2027, 1, 5)), throwsA(anything));
    }
    await expectLater(
      deposits.issue('w', 'o-1', draftRevision: 2, requestId: 'r-1', reviewedDigest: 'd'),
      throwsA(anything),
    );
    const order = {'p_workspace_id': 'w', 'p_order_id': 'o-1'};
    expect(server.sent('prepare_order_deposit_v1'), [
      {...order, 'p_percent': 30, 'p_amount_minor': null, 'p_due_on': '2027-01-05'},
      {...order, 'p_percent': null, 'p_amount_minor': 30000, 'p_due_on': '2027-01-05'},
    ]);
    expect(server.sent('issue_order_deposit_v1'), [
      {...order, 'p_draft_revision': 2, 'p_request_id': 'r-1', 'p_reviewed_digest': 'd'},
    ]);
  });

  test('each refusal of a deposit has its own words', () async {
    Future<Object?> record() => orders.recordPayment('w', 'o-1', input: _input(vat: 5000), requestId: 'r-1');
    server.answers['record_order_payment_v1'] = (_) => refusal(DkCode.dkq23, details: {'number': 'A-7', 'due_minor': 20000});
    expect(await _refused(record), allOf(contains('A-7'), contains('200.00')));
    server.answers['record_order_payment_v1'] = (_) => refusal(DkCode.dkq02, details: {'vat_minor': 4000});
    expect(await _refused(record), _en.orderDepositVatChanged);
    server.answers['record_order_payment_v1'] = (_) => refusal(DkCode.dkq02);
    expect(await _refused(record), isNot(_en.orderDepositVatChanged), reason: 'the order changed, not the VAT');
  });

  test('a change below the deposits and a rest that is kept are two different refusals', () async {
    final said = refusal(DkCode.dkq16, details: 'advance,1250');
    server.answers
      ..['confirm_customer_order_v1'] = ((_) => said)
      ..['customer_order_rest_preview_v1'] = ((_) => said);
    final change = await _refused(() => orders.confirm('w', 'o-1', revision: 2, version: 1));
    final rest = await _refused(() => orders.previewRest('w', 'o-1', revision: 1));
    expect(change, _en.orderBelowDeposits('€12.50'));
    expect(rest, allOf(contains('12.50'), isNot(change)));
  });
}
