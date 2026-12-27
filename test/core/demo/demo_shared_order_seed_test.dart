// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two of the orders the Atelier and Kessler Conseil both have when a visitor opens the Demo: of one a change waits for the
// Atelier, of the other the two documents differ and each side has said why. Read from the stores, and walked from the list
// of orders to the page of each, on a phone and on a desk.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/fake_counterparts.dart';
import 'package:deskilo/core/demo/demo_businesses_summary.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_counterpart_seed.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/demo_journeys.dart' show pumpDemo;

const _atelier = demoFirstSpaceId, _kessler = demoFreelancerSpaceId;

/// The goods by which each of the two orders is found, in both businesses.
const _cushions = 'Meditation cushion', _bands = 'Exercise band';

/// A phone and a desk.
const _sizes = [Size(390, 844), Size(1440, 1000)];

/// The Atelier's own order of [goods], from its store.
PurchaseOrder _purchase(DemoFixture fixture, String goods) => fixture.stores
    .at(DemoSpaceKey.home)
    .orders
    .orders
    .firstWhere((o) => o.lines.any((l) => l.description == goods));

/// The shared order of [goods] as [business] reads it, with whoever works there signed in.
Future<Counterpart> _shared(DemoFixture fixture, String business, String goods) async {
  fixture.becomePersona(business == _atelier ? DemoPersona.owner : DemoPersona.member);
  final id = _purchase(fixture, goods).id;
  if (business == _atelier) {
    return (await demoCounterparts(fixture).of(_atelier))!.firstWhere(
      (c) => c.documents[CounterpartKind.purchaseOrder] == id,
    );
  }
  final sales = await demoCustomerOrders(fixture, DemoSpaceKey.freelancer).orders(_kessler);
  final sale = sales.orders.firstWhere((o) => o.current?.lines.any((l) => l.description == goods) ?? false);
  return (await demoCounterparts(fixture).of(_kessler))!.firstWhere(
    (c) => c.documents[CounterpartKind.salesOrder] == sale.id,
  );
}

/// How many decisions Me says wait at the Atelier.
Future<int> _waitingInMe(DemoFixture fixture) async =>
    (await DemoMyWaiting(fixture).read()).firstWhere((w) => w.workspaceId == _atelier).count;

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

/// The [words] on the card of the shared order; the list beside it may say the same.
Finder _onCard(String words) =>
    find.descendant(of: find.byKey(const ValueKey('counterpart-card')), matching: find.text(words));

/// The Demo as its visitor opens it, on the Atelier's purchase orders at [size].
Future<DemoFixture> _purchaseOrders(WidgetTester tester, Size size) async {
  final journey = await pumpDemo(tester, openHub: false, size: size);
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go('/money/purchase-orders');
  await _settle(tester);
  return journey.fixture;
}

/// Opens the Atelier's order of [goods] from its row in the list.
Future<void> _openRow(WidgetTester tester, DemoFixture fixture, String goods, Size size) async {
  final reference = _purchase(fixture, goods).reference;
  final row = find.byKey(ValueKey(size.width < 600 ? 'purchase-order-$reference' : 'purchase-order-number-$reference'));
  await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).last);
  await tester.tap(row);
  await _settle(tester);
}

void main() {
  test('one order waits for the Atelier: Kessler Conseil has fewer cushions, and a week later', () async {
    final fixture = DemoFixture.build();
    final read = await _shared(fixture, _atelier, _cushions);
    final sync = read.sync!;
    expect((read.partner, read.state, sync.state), (
      'Kessler Conseil',
      CounterpartState.linked,
      CounterpartSyncState.pendingBuyer,
    ));
    final ask = sync.toAnswer!;
    int of(CounterpartTerms terms) =>
        terms.lines.firstWhere((l) => l.description == _cushions).quantity.toInt();
    expect((of(sync.mine.terms!), of(ask.terms!)), (20, 16));
    expect(ask.terms!.wantedOn!.difference(sync.mine.terms!.wantedOn!).inDays, inInclusiveRange(6, 7));
    expect(ask.madeAt.isBefore(fixture.seededAt), isTrue);
    final there = (await _shared(fixture, _kessler, _cushions)).sync!;
    expect((there.state, there.toAnswer?.id, of(there.mine.terms!)), (CounterpartSyncState.pendingBuyer, null, 16));
  });

  test('of the other order the two documents differ, and each side reads why the other said no', () async {
    final fixture = DemoFixture.build();
    for (final (business, reason) in [
      (_atelier, 'The price of rubber went up'),
      (_kessler, 'We agreed on 6.50'),
    ]) {
      final sync = (await _shared(fixture, business, _bands)).sync!;
      expect((sync.state, sync.reason, sync.asks.length), (CounterpartSyncState.diverged, CounterpartSyncReason.terms, 0));
      expect((sync.canTake, sync.canSend), (true, true));
      final own = business == _atelier ? CounterpartSide.buyer : CounterpartSide.seller;
      final refused = sync.answered.firstWhere((a) => a.side == own);
      expect((refused.applied, refused.reason), (false, reason));
    }
  });

  test('Me counts the change that waits, until it is answered', () async {
    final fixture = DemoFixture.build();
    final ask = (await _shared(fixture, _atelier, _cushions)).sync!.toAnswer!;
    final before = await _waitingInMe(fixture);
    await demoCounterparts(fixture).acceptChange(_atelier, ask, requestId: 'yes');
    expect(await _waitingInMe(fixture), before - 1);
  });

  for (final size in _sizes) {
    final width = size.width.toInt();

    testWidgets('at $width the change that waits is opened from the list of orders and accepted', (tester) async {
      final fixture = await _purchaseOrders(tester, size);
      final id = (await tester.runAsync(() => _shared(fixture, _atelier, _cushions)))!.id;
      final waits = ValueKey('counterpart-change-$id');
      expect(find.descendant(of: find.byKey(waits), matching: find.textContaining('Kessler Conseil')), findsWidgets);
      await _press(tester, waits);
      // seen as the order opens, without scrolling
      final asks = tester.getRect(_onCard('Kessler Conseil asks for a change and waits for your answer.'));
      expect(asks.bottom, lessThan(size.height));
      expect(_onCard('$_cushions: quantity 16 pc, was 20 pc'), findsOneWidget);
      await _press(tester, const ValueKey('counterpart-change-accept'));
      expect(find.text('Both documents say the same.'), findsOneWidget);
      expect(find.byKey(const ValueKey('counterpart-change-accept')), findsNothing);
      expect(_purchase(fixture, _cushions).lines.first.quantity, 16);
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $width the order that differs says why and offers both ways out', (tester) async {
      final fixture = await _purchaseOrders(tester, size);
      await _openRow(tester, fixture, _bands, size);
      expect(find.text('The two documents differ.'), findsOneWidget);
      expect(
        find.text('Kessler Conseil refused your last change: The price of rubber went up'),
        findsOneWidget,
      );
      const take = ValueKey('counterpart-take'), send = ValueKey('counterpart-send-mine');
      expect((find.byKey(take).evaluate().length, find.byKey(send).evaluate().length), (1, 1));
      // beside the list the order is narrow on the desk too: one document stands below the other
      final mine = tester.getRect(find.byKey(const ValueKey('counterpart-mine')));
      final theirs = tester.getRect(find.byKey(const ValueKey('counterpart-theirs')));
      expect(theirs.top, greaterThanOrEqualTo(mine.bottom));
      // the one way out on the phone, the other on the desk
      if (width < 600) {
        await _press(tester, take);
        expect(find.text('Both documents say the same.'), findsOneWidget);
        expect(_purchase(fixture, _bands).lines.single.unitPriceCents, 720);
      } else {
        await _press(tester, send);
        expect(find.text('Your change waits for the answer of Kessler Conseil.'), findsOneWidget);
        expect(_purchase(fixture, _bands).lines.single.unitPriceCents, 650);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
