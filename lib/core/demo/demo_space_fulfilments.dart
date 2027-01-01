// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4178 -- the engagements of the services ordered, one store per Demo space, built
// when first read and kept for the session: over the space's own quotes and invoices
// (it reads them and changes none). Kessler Conseil's training engagement is done
// before its invoice (demo_space_finish.dart).
import 'data/fake_service_fulfilments.dart';
import 'data/money/demo_invoice_standing.dart' show demoPaidAnswer;
import 'demo_fixture.dart';
import 'demo_spaces.dart';

final _made = Expando<Map<DemoSpaceKey, FakeServiceFulfilmentRepository>>('demo engagements');

/// The stores made so far in [fixture]. The space of [key] is whole first: it records its engagements itself, once,
/// whoever asks for them before the space.
Map<DemoSpaceKey, FakeServiceFulfilmentRepository> _madeWith(DemoFixture fixture, DemoSpaceKey key) {
  fixture.space(key);
  return _made[fixture] ??= {};
}

/// The engagements of [key]'s space in [fixture]'s session.
FakeServiceFulfilmentRepository demoServiceFulfilments(DemoFixture fixture, DemoSpaceKey key) =>
    _madeWith(fixture, key).putIfAbsent(key, () {
      final stores = fixture.stores.at(key);
      return FakeServiceFulfilmentRepository(
        workspaceId: key.id,
        quotes: stores.customerQuotes,
        invoices: () => fixture.space(key).money.invoices,
        matches: () => fixture.space(key).money.invoiceMatchesStore,
        paidInCollective: (invoice) => switch (demoPaidAnswer(fixture.space(key).money, invoice)) {
          (collected: true, :final cents, whole: _, givenUp: _, completedAt: _) => cents,
          _ => null,
        },
        hasCustomer: (id) => stores.billingCustomers.of(key.id).any((p) => p.subjectId == id),
        actor: () => fixture.actor.memberId,
        clock: () => fixture.seededAt,
      );
    });
