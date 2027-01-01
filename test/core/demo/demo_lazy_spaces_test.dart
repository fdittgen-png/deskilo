// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3846 — the Demo builds a space when it is first read, not all of them at
// the start. Counted, not timed: how many spaces exist at the first frame,
// that opening another builds exactly that one, and that what a space holds
// does not depend on when it was built nor on what was asked of it first.
import 'package:deskilo/core/demo/data/money/demo_goods_delivery.dart' show demoGoodsDeliveryMade;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/demo/demo_space_fulfilments.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/presentation/demo_workspace.dart';
import 'package:deskilo/core/demo/routing/demo_space_stock_kit.dart';
import 'package:deskilo/features/money/providers/guest_pass_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// What a space holds, as figures that do not move with the order of a build.
Future<List<Object>> _figures(DemoFixture f, DemoSpaceKey key) async {
  final space = f.space(key);
  final invoices = space.money.invoices;
  return [
    space.reservations.reservations.length,
    space.floorPlan.seats.length,
    invoices.length,
    invoices.fold<int>(0, (sum, i) => sum + i.totalCents),
    space.money.ledger.length,
    space.workspaces.otherMembers.length + 1,
    (await f.stores.at(key).buying.purchases.fetchPurchases(key.id)).length,
    (await f.stores.at(key).bank.fetchStatements(key.id)).length,
  ];
}

/// The reference business and the shop keep goods.
bool _keepsStock(DemoSpaceKey key) => key == DemoSpaceKey.home || key == DemoSpaceKey.shop;

/// Whom a page may ask for a business before anything else of it was read.
final _firstAsked = <String, Object Function(DemoFixture f, DemoSpaceKey key)>{
  'the business': (f, key) => f.space(key),
  'its stores': (f, key) => f.stores.at(key),
  'its sales orders': demoCustomerOrders,
  'its engagements': demoServiceFulfilments,
  'its stock': (f, key) => _keepsStock(key) ? DemoStocks.on(f).at(key) : f.space(key),
};

/// What the seeds of a business wrote: its orders with their numbers, what left for them, its engagements and its goods.
Future<List<Object>> _written(DemoFixture f, DemoSpaceKey key) async {
  final money = f.space(key).money;
  final orders = (await demoCustomerOrders(f, key).orders(key.id)).orders;
  final shipped = demoGoodsDeliveryMade(money)?.shippedOf({for (final o in orders) o.id});
  return [
    [for (final o in orders) (o.id, o.reference)],
    [
      if (shipped != null)
        for (final s in shipped) s.delivery.id,
    ],
    [for (final e in money.numberSequences.entries) (e.key, e.value.nextValue)],
    (await demoServiceFulfilments(f, key).fulfilments(key.id)).length,
    if (_keepsStock(key)) DemoStocks.on(f).at(key).ledger.movements.length,
  ];
}

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  testWidgets('the first frame of the Demo has built one space, the main one', (
    tester,
  ) async {
    final root = ProviderContainer();
    addTearDown(root.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: root,
        child: const DemoWorkspace(
          child: MaterialApp(home: Scaffold(body: Text('first frame'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final fixture = root.read(demoSessionControllerProvider).fixture;
    expect(find.text('first frame'), findsOneWidget);
    // The measure of #3846: before, every space was built here (seven); now
    // one is.
    expect(fixture.builtSpaces, {DemoSpaceKey.home});
    expect(fixture.stores.made.difference({DemoSpaceKey.home}), isEmpty);
    // The switcher still lists them all, from their rows alone.
    expect(
      fixture.workspaces.workspaces.map((w) => w.id).toSet(),
      DemoSpaceKey.listedAtStart.map((k) => k.id).toSet(),
    );
  });

  test('the main space\'s providers build no other space; opening a space '
      'builds exactly that one', () async {
    final f = DemoFixture.build();
    final home = f.workspaces.workspaces.first;
    final london = f.workspaces.workspaces.firstWhere(
      (w) => w.id == DemoSpaceKey.london.id,
    );
    var open = home;
    final container = ProviderContainer(
      overrides: [
        ...demoOverrides(f),
        currentWorkspaceProvider.overrideWith((ref) async => open),
      ],
    );
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    // What the first screens of the main space read.
    container
      ..read(workspaceRepositoryProvider)
      ..read(floorPlanRepositoryProvider)
      ..read(expenseRepositoryProvider)
      ..read(purchaseRepositoryProvider)
      ..read(guestPassRepositoryProvider);
    expect(f.builtSpaces, {DemoSpaceKey.home});

    open = london;
    container.invalidate(currentWorkspaceProvider);
    await container.read(currentWorkspaceProvider.future);
    container
      ..read(floorPlanRepositoryProvider)
      ..read(expenseRepositoryProvider)
      ..read(purchaseRepositoryProvider)
      ..read(guestPassRepositoryProvider);
    expect(f.builtSpaces, {DemoSpaceKey.home, DemoSpaceKey.london});
    expect(f.stores.made, {DemoSpaceKey.home, DemoSpaceKey.london});
  });

  test('a space holds the same whether it is built first or last, and '
      'whichever persona is looked through when it is', () async {
    final forward = DemoFixture.build();
    final backward = DemoFixture.build();
    final viewedAsMember = DemoFixture.build()
      ..becomePersona(DemoPersona.member);
    final keys = DemoSpaceKey.listedAtStart;
    final inOrder = <DemoSpaceKey, List<Object>>{};
    for (final key in keys) {
      inOrder[key] = await _figures(forward, key);
    }
    for (final key in keys.reversed) {
      expect(
        await _figures(backward, key),
        inOrder[key],
        reason: '${key.label} built in the other order',
      );
    }
    for (final key in [keys[3], keys[0], keys[6], keys[1]]) {
      expect(
        await _figures(viewedAsMember, key),
        inOrder[key],
        reason: '${key.label} built while looking as a member',
      );
    }
    // Each space is coherent: the fail-closed check of the start, at its build.
    expect(forward.validateAllSpaces(), isEmpty);
    // Checking every space builds the freelancer's and the shop's too (#4168, #4365): listed for Bruno only.
    expect(forward.builtSpaces, {...keys, DemoSpaceKey.freelancer, DemoSpaceKey.shop});
  });
  test('what a business did before the visit is written once, whichever part of it is asked for first', () async {
    for (final key in DemoSpaceKey.values) {
      List<Object>? first;
      for (final MapEntry(key: what, value: ask) in _firstAsked.entries) {
        final f = DemoFixture.build();
        ask(f, key);
        final now = await _written(f, key);
        expect(now, first ??= now, reason: '${key.name}, $what first');
      }
    }
  });
}
