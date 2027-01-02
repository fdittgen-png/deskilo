// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class pass at 0.00 in the desk's tasks as the Demo keeps them: it is there at once and counts down, and no invoice of
// zero is written; asked twice it is one pass. A pass with a price still waits for its invoice.
import 'package:deskilo/features/sessions/data/in_memory_session_desk_tasks.dart';
import 'package:deskilo/features/sessions/domain/session_holdings.dart';
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:flutter_test/flutter_test.dart';

SessionProduct _product(String id, int priceMinor) => SessionProduct(
  id: id, kind: SessionProductKind.sessionPass, name: id, sessions: 2, validityDays: 30, priceMinor: priceMinor, currency: 'EUR');

void main() {
  test('a pass without a price is held at once, without an invoice', () async {
    final invoiced = <String>[];
    final desk = InMemorySessionDeskTasks(
      products: (_) async => [_product('free', 0), _product('paid', 1500)],
      invoicesOn: () => true,
      invoice: (_, {required requestId, required holderId, required product, month}) async {
        invoiced.add(product.id);
        return 'invoice';
      },
      today: () => DateTime.utc(2026, 12, 30),
      paid: (_) => false,
    );
    Future<void> sell(String request, String product) => desk.sell('ws-1', requestId: request, holderId: 'm', productId: product);
    await sell('r1', 'free');
    await sell('r1', 'free');
    expect(invoiced, isEmpty);
    expect(desk.classesLeftOf('m'), 2);
    expect(desk.takeClass('m'), isNotNull);
    expect(desk.classesLeftOf('m'), 1);

    await sell('r2', 'paid');
    expect(invoiced, ['paid']);
    expect({for (final e in desk.heldBy('m')) e.name: e.state}, {'free': HeldState.active, 'paid': HeldState.pending});
  });
}
