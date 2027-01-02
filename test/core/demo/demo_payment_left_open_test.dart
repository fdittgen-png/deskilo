// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo keeps what a payment left open as the server does: the approver reads it, whoever may match payments finds it
// under What needs you until the invoice is matched, and nobody else does.
import 'package:deskilo/app/attention_sources/payments_left_open_attention_source.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/money/demo_payment_apply.dart';
import 'package:deskilo/core/demo/data/money/demo_payment_gateway_repository.dart';
import 'package:deskilo/core/demo/data/money/demo_payments_left_open.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/events/application/decide_event.dart';
import 'package:deskilo/features/events/domain/left_out_invoice.dart';
import 'package:deskilo/features/money/domain/payment_claims.dart';
import 'package:deskilo/features/money/domain/payment_provider.dart';
import 'package:deskilo/features/money/providers/payments_left_open_provider.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show MatchResolution;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_outbox_journeys.dart';
import '../../helpers/demo_payment_journeys.dart';

const _bill = 'demo-invoice-bruno';

/// What Bruno says he pays: all that is due on his bill.
InvoiceClaim _claim(DemoFixture f) => InvoiceClaim(
  period: brunoPeriod(f),
  amountCents: demoStillDue(f.money, f.money.invoices.firstWhere((i) => i.id == _bill)),
  invoiceIds: const [_bill],
);

/// The bill of Bruno in [currency] from now on: a payment in the currency of the space cannot pay another.
void _billIn(DemoMoney money, String currency) {
  final at = money.invoices.indexWhere((i) => i.id == _bill);
  money.invoices[at] = money.invoices[at].copyWith(currency: currency);
}

/// Bruno says that he paid his bill, and the business looks again; the id of what he said.
Future<String> _declared(DemoFixture f) async {
  f.becomePersona(DemoPersona.member);
  final id = await f.money.accountCommands.declareInvoicesPaid(workspaceId: 'ws-1', memberId: bruno, claim: _claim(f));
  f.becomePersona(DemoPersona.owner);
  return id;
}

/// The lines of What needs you about Bruno's bill, read anew.
Future<List<(String, String?)>> _lines(ProviderContainer c) async {
  c.invalidate(paymentsLeftOpenProvider);
  final lines = FutureProvider(paymentsLeftOpenAttention.lines);
  final held = c.listen(lines, (_, _) {});
  await pumpEventQueue(); // the business is settled over several turns, and the source is asked again
  final read = await c.read(lines.future);
  held.close();
  return [for (final line in read) (line.subject, line.route)];
}

void main() {
  test('a declared payment that does not reach its invoice is told to the approver and listed until it is matched', () async {
    await withDemoSession((f, outbox, c) async {
      final id = await _declared(f);
      _billIn(f.money, 'USD');
      expect(await _lines(c), isEmpty, reason: 'nobody has approved it');
      await f.events.respond(id, accept: true);

      final told = (await leftOutOfPayment(f.events, id))!.single;
      expect((told.invoiceId, told.reason), (_bill, LeftOutReason.currency));
      expect(await _lines(c), [('currency', '/invoices/$_bill')]);

      _billIn(f.money, 'EUR');
      await f.money.invoiceCommands.matchInvoice(
        invoiceId: _bill,
        paymentLedgerId: (await c.read(paymentsLeftOpenProvider('ws-1').future)).single.paymentId,
        resolution: MatchResolution.exact,
      );
      expect(await _lines(c), isEmpty, reason: 'the invoice is matched');
    });
  });

  test('an online payment that does not reach its invoice is listed, though nobody approved it', () async {
    await withDemoSession((f, outbox, c) async {
      final start = await gatewayOf(c).createClaimOrder(
        provider: PaymentProvider.paypal,
        workspaceId: 'ws-1',
        memberId: bruno,
        currencyCode: 'EUR',
        claim: _claim(f),
        requestId: 'req-open',
      );
      _billIn(f.money, 'USD');
      await gatewayOf(c).resolveOrder(start.orderId!, DemoPaymentOutcome.paid);
      expect(await _lines(c), [('currency', '/invoices/$_bill')]);
      final row = (await c.read(paymentsLeftOpenProvider('ws-1').future)).single;
      expect((row.online, row.payerId), (true, bruno));
    });
  });

  test('a payment that reaches its invoice is not listed', () async {
    await withDemoSession((f, outbox, c) async {
      final id = await _declared(f);
      await f.events.respond(id, accept: true);
      expect(await leftOutOfPayment(f.events, id), isEmpty);
      expect(await _lines(c), isEmpty);
    });
  });

  test('somebody who may not match payments is refused the list', () async {
    final f = DemoFixture.build();
    final others = {for (final p in WorkspacePermission.values) p.wireName}..remove(WorkspacePermission.issueInvoices.wireName);
    await expectLater(DemoPaymentsLeftOpen(f.money, () async => others).leftOpen('ws-1'), throwsA(isA<PostgrestException>()));
  });
}
