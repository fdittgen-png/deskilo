// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 P4 Demo -- a carnet and a day package sold at the Demo's till are written as the server writes them
// (session_entitlements_on_counter_sale, 1123): the carnet's half-days to the person who holds it, the 5-day pack as
// this month's extension; a pass is sold to a named person and whole; a correction takes back what it sold. The
// Demo's till is wired to its space's catalogue.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/price_units.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = 'ws-1';
const _bruno = 'member-2';

/// The Demo with the one catalogue on, and a till wired to its space's catalogue as the Demo's routing wires it.
({DemoFixture fixture, DemoTill till}) _demo() {
  final fixture = DemoFixture.build();
  final home = fixture.space(DemoSpaceKey.home);
  final w = home.workspaces.workspaces.firstWhere((w) => w.id == _ws);
  home.workspaces.workspaces[home.workspaces.workspaces.indexOf(
    w,
  )] = w.copyWith(
    featureFlags: {...w.featureFlags, WorkspaceFeature.useCatalogue.name: true},
  );
  final till = DemoTill(
    country: 'FR',
    currency: 'EUR',
    vatPercent: 20,
    passes: () => home.money.useCatalogue,
  );
  return (fixture: fixture, till: till);
}

/// [item] x [quantity] sold for cash to [customer]; the receipt's id.
Future<String> _sell(
  DemoTill till,
  String item,
  String quantity, {
  String? customer,
  String id = 's',
}) async {
  final d = await till.draft(
    _ws,
    requestId: '$id-draft',
    lines: [
      TillLine(itemId: item, name: item, quantity: quantity, unit: 'piece'),
    ],
    header: TillDraftHeader(customerId: customer),
  );
  await till.finalize(
    _ws,
    requestId: '$id-paid',
    receiptId: d.receiptId,
    expectedRevision: d.revision,
    tenders: [TillTender(kind: 'cash', amountMinor: d.totals.grossMinor)],
  );
  return d.receiptId;
}

Future<int> _held(DemoFixture f) async =>
    (await f.space(DemoSpaceKey.home).money.useCatalogue.held(_ws, _bruno))
        .left[PriceUnit.halfDay] ??
    0;

void main() {
  test('a carnet sold at the till is held by its buyer; the 5-day pack extends this month', () async {
    final (:fixture, :till) = _demo();
    final catalogue = fixture.space(DemoSpaceKey.home).money.useCatalogue;
    final before = await _held(fixture);

    final carnet = await _sell(
      till,
      demoCarnetTenItem,
      '1',
      customer: _bruno,
      id: 'carnet',
    );
    expect(
      await _held(fixture),
      before + 10,
      reason: 'the carnet of 10 half-days, sold to Bruno',
    );
    expect(catalogue.tillCarnets.single, (
      memberId: _bruno,
      productId: 'demo-carnet-10',
      halfDays: 10,
      lineId: '$carnet-line-1',
    ));

    await _sell(till, demoDayPackItem, '2', customer: _bruno, id: 'pack');
    expect(
      catalogue.extensions.map((e) => (e.memberId, e.halfDays)),
      [(_bruno, 10), (_bruno, 10)],
      reason:
          'two 5-day packs: two of this month\'s extensions of 10 half-days',
    );
    expect(await _held(fixture), before + 10 + 20);
  });

  test('a pass is sold to a named person and whole, or the sale is refused and nothing is written', () async {
    final (:fixture, :till) = _demo();
    final catalogue = fixture.space(DemoSpaceKey.home).money.useCatalogue;
    Future<String?> reason(String quantity, String? customer) async {
      try {
        await _sell(
          till,
          demoCarnetTenItem,
          quantity,
          customer: customer,
          id: 'r$quantity$customer',
        );
        return null;
      } on PostgrestException catch (e) {
        return '${e.code} ${e.details}';
      }
    }

    expect(await reason('1', null), contains('holder_required'));
    expect(await reason('1.5', _bruno), contains('whole_units'));
    final people = fixture.space(DemoSpaceKey.home).workspaces.otherMembers;
    final bruno = people.indexWhere((m) => m.id == _bruno);
    people[bruno] = people[bruno].copyWith(status: MemberStatus.exited);
    expect(await reason('1', _bruno), contains('holder_left'), reason: 'who left can use none of it');
    expect([...catalogue.tillCarnets, ...catalogue.extensions], isEmpty);
  });

  test(
    'a corrected sale takes back the carnet and the extension it sold',
    () async {
      final (:fixture, :till) = _demo();
      final catalogue = fixture.space(DemoSpaceKey.home).money.useCatalogue;
      final before = await _held(fixture);
      final carnet = await _sell(
        till,
        demoCarnetTenItem,
        '1',
        customer: _bruno,
        id: 'carnet',
      );
      final pack = await _sell(
        till,
        demoDayPackItem,
        '1',
        customer: _bruno,
        id: 'pack',
      );

      for (final (id, receipt) in [('c1', carnet), ('c2', pack)]) {
        await till.correct(
          _ws,
          requestId: id,
          originalId: receipt,
          lines: [
            CounterBookQuantity(lineId: '$receipt-line-1', quantity: '1'),
          ],
          reason: 'returned',
        );
      }
      expect([...catalogue.tillCarnets, ...catalogue.extensions], isEmpty);
      expect(await _held(fixture), before);
    },
  );

  test('with the one catalogue off, a till sale writes no pass', () async {
    final fixture = DemoFixture.build();
    final home = fixture.space(DemoSpaceKey.home);
    final w = home.workspaces.workspaces.firstWhere((w) => w.id == _ws);
    home.workspaces.workspaces[home.workspaces.workspaces.indexOf(w)] = w
        .copyWith(
          featureFlags: {
            ...w.featureFlags,
            WorkspaceFeature.useCatalogue.name: false,
          },
        );
    final till = DemoTill(
      country: 'FR',
      currency: 'EUR',
      vatPercent: 20,
      passes: () => home.money.useCatalogue,
    );
    await _sell(till, demoCarnetTenItem, '1', customer: _bruno);
    expect(home.money.useCatalogue.tillCarnets, isEmpty);
  });
}
