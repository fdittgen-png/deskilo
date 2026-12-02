// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4573 -- the customer's age confirmed at the till is kept on the receipt line: an item with a minimum age is sold once
// the cashier confirms the age, the line goes to the server with the age confirmed, and the receipt it becomes says the
// age was checked, on a phone and on a desk. The server's side (the refusal without it, the frozen fact) is pgTAP 657.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/counter_till.dart' show TillDraft, TillDraftHeader;
import 'package:deskilo/features/money/domain/till_line.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart' show tillDrawerPortProvider;
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// The Demo shop's items, its syrup sold from 18.
class _WithAgeLimit extends DemoStockQueries {
  // ignore: use_super_parameters, the super parameter is private and cannot be named here
  _WithAgeLimit(DemoStockLedger ledger) : super(ledger);

  @override
  Future<List<StockItem>> items(String workspaceId) async => [
    for (final i in await super.items(workspaceId))
      if (i.id == 'demo-item-syrup') StockItem(id: i.id, name: i.name, unit: i.unit, minAge: 18) else i,
  ];
}

/// The Demo till, keeping the lines each draft sent.
class _Sent extends DemoTill {
  _Sent() : super(country: 'FR', currency: 'EUR', vatPercent: 20);

  final sent = <TillLine>[];

  @override
  Future<TillDraft> draft(String workspaceId, {required String requestId, required List<TillLine> lines, String? receiptId, int? expectedRevision, TillDraftHeader header = const TillDraftHeader()}) {
    sent
      ..clear()
      ..addAll(lines);
    return super.draft(workspaceId, requestId: requestId, lines: lines, receiptId: receiptId, expectedRevision: expectedRevision, header: header);
  }
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _settle(tester);
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} an item sold from 18 is sold once the age is confirmed, and its receipt says the age was checked', (tester) async {
      final till = _Sent();
      await pumpApp(
        tester,
        const TillRoute(),
        size: size,
        overrides: [
          ...standardTestOverrides(),
          stockQueriesProvider.overrideWithValue(_WithAgeLimit(DemoStockLedger('ws-1', DemoStockConfigCommands('ws-1')))),
          tillPortProvider.overrideWithValue(till),
          tillDrawerPortProvider.overrideWithValue(DemoTillDrawer()),
        ],
      );
      await _settle(tester);

      await _tap(tester, 'till-key-demo-item-syrup');
      await _tap(tester, 'till-age-yes');
      expect(till.sent.where((l) => l.itemId == 'demo-item-syrup').single.toJson()['age_confirmed'], 18,
          reason: 'the line goes to the server with the age confirmed');

      await _tap(tester, 'till-pay');
      await _tap(tester, 'till-cash-exact');
      await _tap(tester, 'till-show-receipt');
      expect(find.text(_en.tillReceiptAgeChecked('18')), findsOneWidget, reason: 'the receipt says the age was checked');
      expect(tester.takeException(), isNull);
    });
  }
}
