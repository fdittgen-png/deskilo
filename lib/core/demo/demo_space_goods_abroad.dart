// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one place that connects what a Demo space says of goods that cross a border with the customers, the profiles, the
// quotes and the orders it reads.
import 'data/fake_customer_orders.dart';
import 'data/fake_customer_quotes.dart';
import 'data/money/demo_vies_repository.dart';
import 'data/money/standalone/demo_goods_abroad.dart';
import 'data/money/standalone/demo_goods_proofs.dart';
import 'demo_fixture.dart';
import 'demo_spaces.dart';
import 'seed/demo_vat_numbers_seed.dart' show demoVatIdOf;

/// What the space [key] of [fixture] says of goods abroad.
DemoGoodsAbroad demoGoodsAbroadOf(DemoFixture fixture, DemoSpaceKey key) =>
    fixture.space(key).money.standaloneInvoiceCommands.abroad;

/// The papers the space [key] of [fixture] holds for goods it invoiced without VAT.
DemoGoodsProofs demoGoodsProofsOf(DemoFixture fixture, DemoSpaceKey key) =>
    fixture.space(key).money.standaloneInvoiceCommands.proofs;

/// Has [abroad] read the customers of the space [key] of [fixture] and the profiles of its people. It is wired with the space
/// itself, so an invoice is asked about its goods whatever page was opened before.
void demoGoodsAbroadReads(DemoFixture fixture, DemoSpaceKey key, DemoGoodsAbroad abroad) => abroad
  ..customers ??= (() => fixture.stores.at(key).billingCustomers)
  ..profiles ??= (() => fixture.profiles)
  ..checks = fixture.viesChecks;

/// The Demo's check of VAT numbers, which keeps what it found where the answer for goods sent abroad reads it.
DemoViesRepository demoViesRepository(DemoFixture fixture) => DemoViesRepository(
  vatIdOf: (memberId) => _checkedVatIdOf(fixture, memberId),
  now: () => fixture.seededAt,
  furtherOf: (memberId, numberId) => [
    for (final key in DemoSpaceKey.values)
      ?fixture.stores.at(key).billingCustomers.vatNumbers.vatIdOf(memberId, numberId),
  ].firstOrNull,
  checks: fixture.viesChecks,
);

/// The VAT number the Demo has checked for [memberId]: that of a billing customer's record, else the one of the person.
String _checkedVatIdOf(DemoFixture fixture, String memberId) {
  for (final key in DemoSpaceKey.values) {
    final party = fixture.stores.at(key).billingCustomers.of(key.id).where((p) => p.subjectId == memberId).firstOrNull;
    if (party != null) return party.draft.vatId;
  }
  return demoVatIdOf(fixture.profiles, memberId);
}

/// Has the [quotes] and [orders] of the space [key] ask about their goods, and an invoice ask about the document it is made
/// from.
void askAboutGoodsAbroad(
  DemoFixture fixture,
  DemoSpaceKey key,
  FakeCustomerQuoteRepository quotes,
  FakeCustomerOrderRepository orders,
) {
  final abroad = demoGoodsAbroadOf(fixture, key)
    ..quoteOf = quotes.goodsById
    ..orderOf = orders.goodsById;
  quotes.abroad = abroad;
  orders.abroad = abroad;
}
