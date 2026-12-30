// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo says of its own till how many sales are missing: the front counter's Saturday, to the cent.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_saturday.dart';
import 'package:deskilo/core/demo/data/till/demo_till_sales_left_out.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/routing/demo_space_till_ports.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("the Saturday of the front counter: twenty sales, 821.34 as its day report has it; none on the Sunday, none at another site", () async {
    final till = seedDemoSaturday(
      DemoTill(
        country: 'FR',
        currency: 'EUR',
        vatPercent: 20,
        drawer: DemoTillDrawer(),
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

  test("the Demo's return, books, figures and French report say the same of the Saturday, to the cent", () async {
    final fixture = DemoFixture.build();
    final money = fixture.space(DemoSpaceKey.home).money;
    DemoTills.on(fixture).join(DemoSpaceKey.home, money);
    final till = money.till()!;
    final book = fixture.stores.at(DemoSpaceKey.home).books;
    final books = await book.fetchPostings(DemoSpaceKey.home.id, book.profiles.first.issuerSiteId, DateTime(2000), DateTime(2100));
    expect(books.blockers, isEmpty, reason: 'every entry of the till has its account');
    // the closed day with receipts for cash: the weekend before it was sold by card alone
    final day = books.postings.lastWhere((p) => p.kind == PostingKind.tillDay);
    final from = day.date, to = day.date;
    final sold = [for (final t in till.taxPoints) if (t.on == from) t];

    expect(sold.fold(0, (a, t) => a + t.grossCents), 82134);
    final held = till.inReturns(from, to);
    expect((held.sales, held.salesMinor, held.notClosed.length), (20, 82134, 0));
    expect(held.days.fold(0, (a, d) => a + d.netCents + d.taxCents), 82134);
    expect(held.days.fold(0, (a, d) => a + d.taxCents), sold.fold(0, (a, t) => a + t.vatCents));

    // the figures are asked by month: whatever else the till sold in it is in them as in the return
    final month = yearMonth(from.year, from.month);
    final kpi = till.kpi(month, month)!;
    final whole = till.inReturns(DateTime(from.year, from.month), DateTime(from.year, from.month + 1, 0));
    expect((kpi.sales, kpi.salesMinor), (whole.sales, whole.salesMinor - whole.correctionsMinor));
    expect(kpi.receivedMinor, kpi.salesMinor + kpi.correctionsMinor, reason: 'the money of the corrected basket is not given back yet');

    final id = await money.taxReporting.saveVatDeclaration(workspaceId: DemoSpaceKey.home.id, periodStart: from, periodEnd: to);
    final declared = money.vatDeclarations.singleWhere((d) => d.id == id);
    expect(declared.tillGrossCents, 82134);
    final without = {for (final i in money.invoices) i.id};
    expect(declared.invoiceCount, lessThanOrEqualTo(without.length), reason: 'a day of the till is no document');

    int credited(BookRole role) => day.lines.where((l) => l.role == role).fold(0, (a, l) => a + l.credit.minor - l.debit.minor);
    expect(credited(BookRole.revenue) + credited(BookRole.revenueGoods) + credited(BookRole.vatOutput), 82134);
    expect(credited(BookRole.vatOutput), sold.fold(0, (a, t) => a + t.vatCents));
    expect(day.lines.fold(0, (a, l) => a + l.debit.minor - l.credit.minor), 0, reason: 'the entry balances');
  });
}
