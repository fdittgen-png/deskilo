// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Kessler Conseil's quote for the Atelier's mats, sent twice and not answered: the Atelier reads on its purchase orders
// what changed, accepts it, and both businesses have their document. The rest are the server's rules in the Demo: what is
// sent back is said on the other side, an older version is not accepted, the same tap twice makes one order.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_counterparts.dart';
import 'package:deskilo/core/demo/demo_businesses_summary.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_counterpart_seed.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoBillingPartyLinks;
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/screens/demo_journeys.dart' show pumpDemo;

const _atelier = demoFirstSpaceId, _kessler = demoFreelancerSpaceId;

/// A refusal with the server's [code].
Matcher _refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

/// The Demo as its owner sees it, who runs the Atelier.
DemoFixture _owner() => DemoFixture.build()..becomePersona(DemoPersona.owner);

/// The quote among what [business] shares.
Future<Counterpart> _quoteAt(DemoFixture fixture, String business) async =>
    (await demoCounterparts(fixture).of(business))!.firstWhere((c) => c.origin == CounterpartKind.quote);

/// The quote that waits at the Atelier.
Future<Counterpart> _waiting(DemoFixture fixture) => _quoteAt(fixture, _atelier);

/// The quote of Kessler Conseil behind it.
Future<CustomerQuote> _quote(DemoFixture fixture) async =>
    (await fixture.stores.at(DemoSpaceKey.freelancer).customerQuotes.quotes(_kessler)).first;

/// A page and its transition, in bounded frames: the Demo keeps timers alive.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

/// Brings the control [key] into sight and presses it.
Future<void> _press(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pump();
  await tester.tap(find.byKey(key));
  await _settle(tester);
}

void main() {
  testWidgets('the quote sent twice is read, accepted, and is an order in both businesses', (tester) async {
    final journey = await pumpDemo(tester, openHub: false, size: const Size(1440, 1600));
    final fixture = journey.fixture;
    final proposal = (await tester.runAsync(() => _waiting(fixture)))!;
    ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go('/money/purchase-orders');
    await _settle(tester);
    final row = ValueKey('counterpart-proposal-${proposal.id}');
    expect(
      find.descendant(of: find.byKey(row), matching: find.textContaining('Kessler Conseil')),
      findsWidgets,
    );
    await _press(tester, row);
    expect(find.textContaining('3,114.00'), findsWidgets);
    expect(find.textContaining('3,500.00'), findsWidgets, reason: 'the amount before the change');
    expect(find.textContaining('Carrying strap'), findsWidgets);
    await _press(tester, const ValueKey('counterpart-add-item-kessler-line-mats'));
    expect(find.textContaining('Your item: Yoga mat'), findsOneWidget);
    await _press(tester, const ValueKey('counterpart-accept'));
    final after = (await tester.runAsync(() => _waiting(fixture)))!;
    final order = fixture.stores.at(DemoSpaceKey.home).orders.orders.byId(
      after.documents[CounterpartKind.purchaseOrder],
    )!;
    expect((order.state, order.orderedThroughLink, order.supplierName), (PurchaseOrderState.sent, true, 'Bruno Kessler'));
    expect(order.lines.fold(0, (sum, l) => sum + l.netCents), 311400);
    expect([for (final l in order.lines) l.serviceId != null], [true, false]);
    expect((await tester.runAsync(() => _quote(fixture)))!.status, QuoteStatus.accepted);
    await _press(tester, const ValueKey('counterpart-open'));
    expect(find.textContaining('Carrying strap'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('it was sent for 3,500.00 and again for 3,114.00, and Me says that it waits', () async {
    final fixture = _owner();
    final proposal = await _waiting(fixture);
    expect((proposal.partner, proposal.canAnswer, proposal.version), ('Kessler Conseil', true, 2));
    expect([for (final v in proposal.versions) v.terms.netCents], [350000, 311400]);
    expect(proposal.versions.last.change!.changed, ['kessler-line-mats']);
    expect(proposal.versions.last.change!.added, ['kessler-line-straps']);
    final before = (await DemoMyWaiting(fixture).read()).firstWhere((w) => w.workspaceId == _atelier).count;
    await demoCounterparts(fixture).refuse(
      _atelier,
      proposal.id,
      version: 2,
      reason: 'Without the straps, please',
      requestId: 'r-1',
    );
    final then = (await DemoMyWaiting(fixture).read()).firstWhere((w) => w.workspaceId == _atelier).count;
    expect(then, before - 1);
    fixture.becomePersona(DemoPersona.member);
    final sent = await _quoteAt(fixture, _kessler);
    expect((sent.state, sent.reason), (CounterpartState.refused, 'Without the straps, please'));
  });

  test('the older version is not accepted, and the same tap twice makes one order', () async {
    final fixture = _owner();
    final shared = demoCounterparts(fixture);
    final proposal = await _waiting(fixture);
    final orders = fixture.stores.at(DemoSpaceKey.home).orders.orders;
    final had = orders.length;
    await expectLater(shared.accept(_atelier, proposal.id, version: 1, requestId: 'r-1'), _refused(DkCode.dkq20));
    expect(orders.length, had);
    final made = await shared.accept(_atelier, proposal.id, version: 2, requestId: 'r-2');
    expect(await shared.accept(_atelier, proposal.id, version: 2, requestId: 'r-2'), made);
    expect(orders.length, had + 1);
  });

  test('a quote taken back into work since is not accepted, and its new version is', () async {
    final fixture = _owner();
    final shared = demoCounterparts(fixture);
    final proposal = await _waiting(fixture);
    final quotes = fixture.stores.at(DemoSpaceKey.freelancer).customerQuotes;
    final quote = await _quote(fixture);
    final draft = await quotes.amend(_kessler, quote.id);
    await expectLater(shared.accept(_atelier, proposal.id, version: 2, requestId: 'r-1'), _refused(DkCode.dkq20));
    await quotes.send(_kessler, quote.id, revision: draft.revision, version: draft.version);
    await shared.propose(
      _kessler,
      CounterpartKind.quote,
      quote.id,
      partnerId: _atelier,
      revision: draft.revision,
      requestId: 'r-2',
    );
    expect((await _waiting(fixture)).version, 3);
    await shared.accept(_atelier, proposal.id, version: 3, requestId: 'r-3');
    expect((await _waiting(fixture)).state, CounterpartState.linked);
  });

  test('an order of the Atelier becomes a draft order at Kessler Conseil', () async {
    final fixture = _owner();
    final shared = demoCounterparts(fixture);
    final orders = fixture.stores.at(DemoSpaceKey.home).orders;
    final draft = await orders.save(
      _atelier,
      'order',
      const PurchaseOrderDraft(
        supplierId: 'demo-supplier-mats',
        lines: [PurchaseOrderLineDraft(description: 'Cork block', quantity: 12, unit: 'pc', unitPriceCents: 650)],
      ),
    );
    final sent = await orders.markSent(_atelier, draft.id, draft.revision, 'sent');
    await shared.propose(
      _atelier,
      CounterpartKind.purchaseOrder,
      sent.id,
      partnerId: _kessler,
      revision: sent.revision,
      requestId: 'r-1',
    );
    fixture.becomePersona(DemoPersona.member);
    final received = (await shared.of(_kessler))!.firstWhere((c) => c.canAnswer);
    final made = await shared.accept(_kessler, received.id, version: 1, requestId: 'r-2');
    expect(made.kind, CounterpartKind.salesOrder);
  });

  test('whoever does not buy for the Atelier reads nothing there, and an ended link ends what waits', () async {
    final fixture = _owner();
    final proposal = await _waiting(fixture);
    fixture.becomePersona(DemoPersona.member);
    expect(await demoCounterparts(fixture).of(_atelier), isEmpty);
    fixture.becomePersona(DemoPersona.owner);
    final links = demoBillingPartyLinks(fixture);
    final link = (await links.linksOf(_kessler)).firstWhere((l) => l.targetWorkspaceId == _atelier);
    await links.revoke(link.id);
    expect((await _waiting(fixture)).state, CounterpartState.ended);
    await expectLater(
      demoCounterparts(fixture).accept(_atelier, proposal.id, version: 2, requestId: 'r-1'),
      _refused(DkCode.dkq22),
    );
  });
}
