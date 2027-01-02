// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of a service at the sizes of a phone and a desk: its unit of sale from the start, its fields apart, its
// actions in sight; and the list, which names the unit an invoice line starts with.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/money/domain/invoice_services.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// The settings of one service: only the unit it is sold in.
class _Settings extends Fake implements StockItemConfig {
  _Settings(this.ownSale);

  @override
  final OwnUnit? ownSale;
  @override
  int get revision => 1;
}

/// The sale units of the services, as the server keeps them.
class _Units extends Fake implements StockConfigCommands {
  final _held = <String, OwnUnit?>{};

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => _Settings(_held[itemId]);

  @override
  Future<StockSaved> saveItemUnits(
    String workspaceId, {
    required String itemId,
    required int expectedRevision,
    required String requestId,
    required ItemUnitsChange change,
  }) async {
    _held[itemId] = change.sale.unit;
    return (id: itemId, revision: 2, replayed: false);
  }
}

/// The services of the demo business on a page of [size].
Future<void> _pump(WidgetTester tester, {required Size size}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  final units = _Units();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      ...standardTestOverrides(money: money),
      stockConfigCommandsProvider.overrideWithValue(units),
      invoiceServiceCatalogueProvider.overrideWithValue(
        ServiceItemCatalogue(money.commercialTerms.fetchServices, saleUnitOf: (_, id) async => units._held[id]?.unit),
      ),
    ],
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/services'));
  await tester.pumpAndSettle();
}

/// A service as an invoice offers it, with the unit and the length the business gave it.
InvoiceService _service({String? saleUnit, int? durationMinutes}) =>
    InvoiceService(id: 's', name: 'Haircut', priceCents: 4500, saleUnit: saleUnit, durationMinutes: durationMinutes);

void main() {
  test('an appointment is sold by the session whatever its length, and a chosen unit goes first', () {
    for (final minutes in [15, 45, 60, 90, 480]) {
      expect(_service(durationMinutes: minutes).soldIn, 'session', reason: '$minutes');
      expect(_service(saleUnit: 'h', durationMinutes: minutes).soldIn, 'h', reason: '$minutes');
    }
    expect(_service().soldIn, 'piece');
  });

  testWidgets('a new service is given its unit in the form, and the list names it', (tester) async {
    await _pump(tester, size: const Size(1440, 1600));
    expect(find.text('kg'), findsNothing);
    expect(find.text('piece'), findsWidgets, reason: 'what Coffee is sold in');
    await tester.tap(_key('services-new'));
    await tester.pumpAndSettle();
    await tester.enterText(_key('services-name'), 'Ironing');
    await tester.enterText(_key('services-price'), '45');
    await tester.ensureVisible(_key('services-sale-unit'));
    await tester.tap(_key('services-sale-unit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('kg').last);
    await tester.pumpAndSettle();
    await tester.tap(_key('services-save'));
    await tester.pumpAndSettle();
    expect(_key('services-save'), findsNothing);
    expect(find.text('Ironing'), findsOneWidget);
    expect(find.text('kg'), findsOneWidget, reason: 'the unit of the new service, in its row');
  });

  for (final size in const [Size(390, 844), Size(820, 700)]) {
    testWidgets('at $size the fields stand apart and the actions stay in sight', (tester) async {
      await _pump(tester, size: size);
      await tester.tap(_key('services-new'));
      await tester.pumpAndSettle();
      double gap(String upper, String lower) =>
          tester.getTopLeft(_key(lower)).dy - tester.getBottomLeft(_key(upper)).dy;
      expect(gap('services-name', 'services-price'), greaterThanOrEqualTo(8));
      expect(gap('services-description', 'services-duration'), greaterThanOrEqualTo(8));
      for (final action in ['services-save', 'services-cancel']) {
        expect(tester.getRect(_key(action)).bottom, lessThanOrEqualTo(size.height), reason: action);
        expect(_key(action).hitTestable(), findsOneWidget, reason: action);
      }
      final list = find.ancestor(of: _key('services-name'), matching: find.byType(SingleChildScrollView)).first;
      expect(tester.getRect(list).right - tester.getRect(_key('services-name')).right, greaterThanOrEqualTo(8),
          reason: 'the scroll bar has room of its own');
      await tester.tap(_key('services-cancel'));
      await tester.pumpAndSettle();
      expect(_key('services-save'), findsNothing);
    });
  }
}
