// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A British business sells at the Demo's till once it declares that it needs no fiscal register, and what the Demo says of
// each country is what the server's own rows say.
import 'dart:io';

import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/till/demo_till_rules.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/routing/demo_space_till_ports.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_counter_day.dart';
import '../../helpers/demo_outbox_journeys.dart' show withDemoSession;

/// The rows a migration writes for the case without a fiscal register: country, operation, specification, version and day.
final _serverRow = RegExp(r"^\s*\('([A-Z]{2})', '(\w+)', 'none', '((?:[^']|'')*)', '((?:[^']|'')*)', date '([\d-]+)'", multiLine: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // the settings are read from the app's bundled asset

  test('the London business of the Demo sells one item in pounds', () => withDemoSession((fixture, outbox, c) async {
    final till = demoTills(fixture, demoSpacesOf((key) => DemoTillDrawer(currency: key.currency))).at(DemoSpaceKey.london);
    final said = await till.readiness(DemoSpaceKey.london.id);
    expect((said.country, said.ready), ('GB', true));
    final open = await till.drawer!.openSession(DemoSpaceKey.london.id, requestId: 'london-open', tillId: 'demo-till-front', floatMinor: 10000);
    final draft = await till.draft(DemoSpaceKey.london.id, requestId: 'london-draft', lines: [const TillLine(itemId: 'demo-item-milk', name: 'Oat milk', quantity: '1', unit: 'l')]);
    expect(open.sessionId, isNotEmpty);
    expect((draft.totals.currency, draft.totals.grossMinor), ('GBP', counterDayPrice('demo-item-milk')));
    final sale = await till.finalize(DemoSpaceKey.london.id, requestId: 'london-sale', receiptId: draft.receiptId,
        expectedRevision: draft.revision, tenders: [TillTender(kind: 'cash', amountMinor: draft.totals.grossMinor)]);
    expect(sale.number, isNotEmpty);
  }));

  test('a British till sells one item in pounds, corrects it and gives the money back', () async {
    final day = await runCounterDay(DemoTill(country: 'GB', currency: 'GBP', vatPercent: 20));
    expect(day.book.byId(day.serviceSale)!.finalized, isTrue);
    expect(day.book.byId(day.correction)!.refundLeftMinor, 0);
    expect(day.receiptsMinor, day.moneyMinor);
  });

  test('without its own declaration a British till is not ready', () async {
    final till = DemoTill(country: 'GB', currency: 'GBP', vatPercent: 20)..declaration = (_) async => 'register_required';
    final TillReadiness said = await till.readiness('ws-demo-london');
    expect(said.ready, isFalse);
    expect(said.operations.map((o) => o.outcome).toSet(), {'unavailable'});
  });

  test('each country of the Demo states the rule, the version and the day the server states', () {
    final server = <String, Set<(String, String, String)>>{};
    for (final f in Directory('supabase/migrations').listSync().whereType<File>()) {
      final text = f.readAsStringSync();
      if (!text.contains('insert into public.counter_country_operations')) continue;
      for (final m in _serverRow.allMatches(text)) {
        (server[m[1]!] ??= {}).add((m[3]!.replaceAll("''", "'"), m[4]!, m[5]!));
      }
    }
    expect(server.keys, containsAll(['DE', 'ES', 'FR', 'GB', 'IT']));
    for (final MapEntry(key: country, value: rows) in server.entries) {
      final demo = demoTillRowFor(country)!;
      expect(rows, {(demo.specification, demo.version, demo.from)}, reason: country);
    }
  });
}
