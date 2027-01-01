// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo past the number 9999, as the server counts (pgTAP 1574): 10000 is issued whole, each series for itself and a new
// year from 1 again; the close of a day names the first and the last receipt as their series counted them, whichever of two
// tills was closed first.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('after 9999 comes 10000, and after the year 0001', () {
    var today = DateTime(2026, 12, 31);
    final money = DemoMoney(clock: () => today);
    money.numberSequences['invoice'] = NumberSequence.fromDb(const {
      'journal': 'invoice',
      'prefix': 'F-',
      'date_part': 'year',
      'digits': 4,
      'reset': 'yearly',
      'next_value': 9999,
      'period_key': '2026',
    });
    expect([for (var i = 0; i < 3; i++) demoDrawNumber(money, 'invoice')], ['F-2026-9999', 'F-2026-10000', 'F-2026-10001']);
    today = DateTime(2027);
    expect(demoDrawNumber(money, 'invoice'), 'F-2027-0001');
  });

  test('the close of a day of two tills names the first and the last receipt as they were issued', () async {
    const ws = 'ws-1', front = 'demo-till-front', market = 'demo-till-market';
    final drawer = DemoTillDrawer()..canSeeFinances = (() => true);
    final sessions = {
      for (final till in [front, market])
        till: (await drawer.openSession(ws, requestId: 'open-$till', tillId: till, floatMinor: 0)).sessionId,
    };
    for (final (till, number) in [(market, 'T-9999'), (front, 'T-10000'), (market, 'T-10001'), (front, 'B-10002')]) {
      drawer.recordCashSale(till, 100, number: number);
    }
    for (final till in [front, market]) {
      await drawer.closeSession(ws, requestId: 'close-$till', sessionId: sessions[till]!, count: const DrawerCount(countedMinor: 200, bankedMinor: 0));
    }
    final day = await drawer.closeDay(ws, requestId: 'day', businessDate: '2026-05-13');
    expect((day.firstReceipt, day.lastReceipt), ('T-9999', 'B-10002'));
    expect(day.salesTotalMinor, 400);
  });
}
