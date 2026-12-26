// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo says of its own till how many sales are missing: the front counter's Saturday, to the cent.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_saturday.dart';
import 'package:deskilo/core/demo/data/till/demo_till_sales_left_out.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("the Saturday of the front counter: twenty sales, 821.34 as its day report has it; none on the Sunday, none at another site", () async {
    final till = seedDemoSaturday(
      DemoTill(
        country: 'FR',
        currency: 'EUR',
        vatPercent: 20,
        drawer: DemoTillDrawer(currency: 'EUR'),
        clock: () => DateTime.utc(2026, 6, 17, 10),
      ),
    );
    final reader = DemoTillSalesLeftOut(
      receipts: (ws) async => (await till.book(ws)).receipts,
      siteOfTill: (_, _) async => null,
      defaultSite: () async => 'main',
      dayOf: (at) => DateTime(at.year, at.month, at.day),
    );
    final saturday = DateTime(2026, 6, 13);
    const said = (currency: 'EUR', sales: 20, salesMinor: 82134, corrections: 0, correctionsMinor: 0);
    expect(await reader.read((workspaceId: 'w', from: saturday, to: saturday, issuerSiteId: null)), [said]);
    expect(await reader.read((workspaceId: 'w', from: saturday, to: saturday, issuerSiteId: 'main')), [said]);
    expect(await reader.read((workspaceId: 'w', from: saturday, to: saturday, issuerSiteId: 'other')), isEmpty);
    expect(await reader.read((workspaceId: 'w', from: DateTime(2026, 6, 14), to: DateTime(2026, 6, 14), issuerSiteId: null)), isEmpty);
  });
}
