// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo counts its own till against the limits for small businesses, by the rule of the server: net, to the cent.
import 'package:deskilo/core/demo/data/money/demo_small_business_turnover.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/routing/demo_space_till_ports.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the turnover of the Demo holds what its till sold, beside its invoices', () async {
    final fixture = DemoFixture.build();
    final money = fixture.space(DemoSpaceKey.home).money;
    final year = money.clock().year;
    final ask = (workspaceId: DemoSpaceKey.home.id, country: 'FR', currency: 'EUR', year: year);
    final invoicesAlone = await DemoSmallBusinessTurnover.of(money).read(ask);

    DemoTills.on(fixture).join(DemoSpaceKey.home, money);
    final soldNet = [
      for (final t in money.till()!.taxPoints)
        if (t.on.year == year) t.grossCents - t.vatCents,
    ].fold(0, (a, b) => a + b);
    final both = await DemoSmallBusinessTurnover.of(money).read(ask);

    expect(soldNet, greaterThan(0));
    expect(both!.turnoverMinor - invoicesAlone!.turnoverMinor, soldNet);
    final everything = both.limits.firstWhere((l) => !l.servicesOnly);
    expect(everything.tillMinor, soldNet, reason: 'the till sells goods, so the limits for goods hold');
  });
}
