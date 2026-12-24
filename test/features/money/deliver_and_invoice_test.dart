// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One press makes order, delivery and invoice, and asked again after any answer it makes nothing twice.
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/deliver_and_invoice.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/at_once_desk.dart';

void main() {
  late AtOnceDesk desk;
  setUp(() async => desk = await AtOnceDesk.accepted());

  test('an accepted quote: one order, one delivery and one invoice, each with its own number', () async {
    final answer = await desk.run().go();
    expect(answer, isA<AtOnceDone>());
    final order = await desk.order(answer.orderId!);
    expect(order.status, OrderStatus.invoiced);
    expect({order.reference, order.invoice?.id, order.invoice?.number}, isNot(contains(null)));
    expect(desk.port.made, hasLength(1));
    desk.expectOnce();
  });

  for (final step in ['fromQuote', 'confirm', 'deliver', 'invoice']) {
    test('the answer to $step is lost, then asked again: nothing is made twice', () async {
      desk.lose(step);
      final run = desk.run();
      final first = await run.go();
      // a lost invoice is looked up in the order at once
      if (step == 'invoice') {
        expect(first, isA<AtOnceDone>());
      } else {
        expect(first, isA<AtOnceStopped>());
        expect(await run.go(), isA<AtOnceDone>());
      }
      await run.go();
      desk.expectOnce();
    });
  }

  test('the answer to the invoice and the look after it are both lost: the next press finds the invoice', () async {
    desk
      ..lose('invoice')
      ..orders.readsFailAfterInvoice = true;
    final run = desk.run();
    final first = await run.go();
    expect((first as AtOnceStopped).missing, AtOnceStep.invoice);
    desk.orders.readsFailAfterInvoice = false;
    expect(await run.go(), isA<AtOnceDone>());
    desk.expectOnce();
  });

  test('pressed twice while it works is one run', () async {
    final run = desk.run();
    final both = await Future.wait([run.go(), run.go()]);
    expect(both.first, same(both.last));
    desk.expectOnce();
  });

  test('the invoice is refused after the delivery: order and delivery stand, the rest is the invoice', () async {
    desk.orders.refuseInvoice = const OrderRefusal(OrderRefusalKind.notAllowed);
    final run = desk.run();
    final stopped = await run.go() as AtOnceStopped;
    expect((stopped.missing, run.next), (AtOnceStep.invoice, AtOnceStep.invoice));
    expect(stopped.outcome, isA<CommandRefused<Object?>>());
    final order = await desk.order(stopped.orderId!);
    expect((order.status, order.invoice, order.somethingLeft), (OrderStatus.confirmed, null, false));
    expect(desk.port.made, hasLength(1));
    desk.orders.refuseInvoice = null;
    expect(await run.go(), isA<AtOnceDone>());
    desk.expectOnce();
  });

  test('another total than the one said is not invoiced', () async {
    final answer = await desk.run(saidTotalCents: 1).go();
    expect(answer, isA<AtOnceDiffers>());
    expect((await desk.order(answer.orderId!)).invoice, isNull);
  });

  test('a line wanted on a later day, which only the order says, stops the run before anything is confirmed', () async {
    desk = AtOnceDesk();
    await desk.accept(AtOnceDesk.workspaceId, wantedOn: DateTime(2026, 10, 9));
    final stopped = await desk.run().go() as AtOnceStopped;
    expect((stopped.missing, stopped.later), (AtOnceStep.confirm, true));
    expect((await desk.order(stopped.orderId!)).status, OrderStatus.draft);
    expect(desk.port.made, isEmpty);
  });

  test('an order somebody cancelled meanwhile goes no further', () async {
    final run = desk.run();
    desk.lose('confirm');
    final id = (await run.go()).orderId!;
    await desk.orders.cancel(AtOnceDesk.workspaceId, id, reason: 'no longer wanted');
    expect((await run.go() as AtOnceStopped).changed, isTrue);
    expect(desk.port.made, isEmpty);
  });
}
