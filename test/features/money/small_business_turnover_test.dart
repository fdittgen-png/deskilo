// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What counts towards the limit for small businesses, on which day it was passed and what is said of it: the app's twin of the
// server's rule, which the Demo and an older server are answered by.
import 'package:deskilo/features/money/domain/small_business_threshold.dart';
import 'package:deskilo/features/money/domain/small_business_turnover.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _de = (workspaceId: 'ws-1', country: 'DE', currency: 'EUR', year: 2026);
const _fr = (workspaceId: 'ws-1', country: 'FR', currency: 'EUR', year: 2026);

/// One document of [month], [goods] and [services] in minor units; a receipt of the till with [till].
SoldDocument _sold(int month, {int goods = 0, int services = 0, bool till = false, String currency = 'EUR', int year = 2026}) => (
  at: DateTime.utc(year, month, 10, 12),
  day: DateTime(year, month, 10),
  till: till,
  kind: till ? 'receipt' : 'invoice',
  number: till ? 'B-$month' : 'R-$month',
  currency: currency,
  goods: goods,
  services: services,
  unsaid: 0,
);

SmallBusinessTurnover _turnover(SmallBusinessAsk ask, List<SoldDocument> sold, {Set<String> told = const {}}) =>
    smallBusinessTurnoverOf(ask: ask, sold: sold, asOf: '${ask.year}-12-28', told: told);

/// The limit of [t] that is [minor].
SmallBusinessLimit _limit(SmallBusinessTurnover t, int minor) => t.limits.singleWhere((l) => l.limitMinor == minor);

SmallBusinessStanding _standing(SmallBusinessTurnover running, {SmallBusinessTurnover? before}) =>
    (running: running, before: before ?? const SmallBusinessTurnover(year: 2025, turnoverMinor: 0, limits: []));

Invoice _invoice({List<InvoiceLine> lines = const [], int net = 1000, bool voided = false, bool regroups = false, DateTime? on}) =>
    Invoice(
      id: 'i', workspaceId: 'ws-1', memberId: 'm', number: 'R-1', issuedAt: on ?? DateTime(2026, 3, 4), period: '2026-03',
      title: 'i', lines: lines, totalCents: net, currency: 'EUR', memberName: '', memberAddress: '', workspaceName: '',
      workspaceAddress: '', issuerName: '', signature: '', settles: [if (regroups) const SettledSource(invoiceId: 'a', number: 'R-0', totalCents: 1000)], voidedAt: voided ? DateTime(2026, 4) : null,
      vatTotals: [InvoiceVatTotal(percent: 0, category: 'E', grossCents: net, netCents: net, vatCents: 0)],
    );

void main() {
  test('the till alone passes the limit, on its day', () {
    final limit = _limit(
      _turnover(_de, [_sold(3, services: 1000000), _sold(5, goods: 1000000, till: true), _sold(8, goods: 600000, till: true)]),
      2500000,
    );
    expect((limit.measuredMinor, limit.tillMinor), (2600000, 1600000));
    expect((limit.passedOn, limit.passedOnInvoices), (DateTime(2026, 8, 10), null));
    expect(limit.passedByTill, isTrue);
  });

  test('invoices alone pass it too, and that is no news of the till', () {
    final t = _turnover(_de, [_sold(3, services: 2600000), _sold(5, goods: 100, till: true)]);
    expect(_limit(t, 2500000).passedByTill, isFalse);
    expect(smallBusinessTillNews(_standing(t)), isEmpty);
  });

  test('exactly at the limit is not passed; one cent more is', () {
    expect(_limit(_turnover(_de, [_sold(3, services: 2500000)]), 2500000).passedOn, isNull);
    expect(_limit(_turnover(_de, [_sold(3, services: 2500001)]), 2500000).passedOn, DateTime(2026, 3, 10));
  });

  test('a business without a till has the sums of its invoices', () {
    final t = _turnover(_de, [_sold(3, services: 100), _sold(4, goods: 200)]);
    expect(t.turnoverMinor, 300);
    expect(t.limits.every((l) => l.tillMinor == 0 && l.passedOn == l.passedOnInvoices), isTrue);
  });

  test('only the year asked for counts', () {
    expect(_turnover(_de, [_sold(12, services: 100, year: 2025), _sold(1, services: 200)]).turnoverMinor, 200);
  });

  test('a correction keeps the day of the limit at once, and takes back the one that ends with the year', () {
    final once = _limit(_turnover(_de, [_sold(3, services: 10100000), _sold(6, goods: -200000, till: true)]), 10000000);
    expect((once.passedOn, once.ends), (DateTime(2026, 3, 10), true));
    final year = _limit(_turnover(_de, [_sold(3, services: 2600000), _sold(6, goods: -200000, till: true)]), 2500000);
    expect((year.passedOn, year.ends, year.isNear), (DateTime(2026, 3, 10), false, true));
  });

  test('another currency is named, never added', () {
    final t = _turnover(_de, [_sold(3, services: 100), _sold(4, services: 900, currency: 'USD')]);
    expect(t.turnoverMinor, 100);
    expect(t.notCounted, [(number: 'R-4', currency: 'USD', amountMinor: 900)]);
  });

  group('France', () {
    test('goods 60 000 and services 30 000 pass 85 000 together, though neither passes its own limit', () {
      final t = _turnover(_fr, [_sold(3, goods: 6000000, till: true), _sold(9, services: 3000000)]);
      expect(_limit(t, 8500000).passedOn, DateTime(2026, 9, 10));
      expect(_limit(t, 9350000).passedOn, isNull);
      expect(_limit(t, 3750000).passedOn, isNull);
    });

    test('goods 10 000 and services 38 000 pass only the limit for services', () {
      final t = _turnover(_fr, [_sold(3, goods: 1000000), _sold(9, services: 3800000)]);
      expect([for (final l in t.limits) if (l.passedOn != null) l.limitMinor], [3750000]);
      expect(_limit(t, 3750000).servicesOnly, isTrue);
    });

    test('services only: the limits for goods do not hold', () {
      final t = _turnover(_fr, [_sold(9, services: 9900000)]);
      expect([for (final l in t.limits) l.limitMinor], [4125000, 3750000]);
    });
  });

  test('the limit at once speaks before the one of the year, a passed one before one that is near', () {
    final near = smallBusinessAlerts(_standing(_turnover(_de, [_sold(3, services: 8500000)])));
    expect([for (final a in near) (a.limit.limitMinor, a.limit.ends)], [(10000000, false), (2500000, true)]);
    final passed = smallBusinessAlerts(_standing(_turnover(_de, [_sold(3, services: 10100000)])));
    expect([for (final a in passed) a.limit.limitMinor], [10000000], reason: 'the lower limit says nothing more');
    final french = smallBusinessAlerts(_standing(_turnover(_fr, [_sold(3, goods: 4000000), _sold(9, services: 4200000)])));
    expect([for (final a in french) (a.limit.limitMinor, a.limit.ends)], [(4125000, true), (9350000, false), (8500000, false)]);
    expect(smallBusinessAlerts(_standing(_turnover(_de, [_sold(3, services: 1000000)]))), isEmpty);
  });

  test('in the new year the limit of the year before is told first', () {
    final before = _turnover((workspaceId: 'ws-1', country: 'DE', currency: 'EUR', year: 2025), [_sold(5, services: 2600000, year: 2025)]);
    final alert = smallBusinessAlerts(_standing(_turnover(_de, []), before: before)).single;
    expect((alert.ended, alert.year.year, alert.limit.effect), (true, 2025, ThresholdEffect.nextYear));
  });

  test('what the till changed is told until it was read', () {
    final sold = [_sold(3, goods: 2600000, till: true)];
    final key = smallBusinessTillNews(_standing(_turnover(_de, sold))).single.limit.key;
    expect(smallBusinessTillNews(_standing(_turnover(_de, sold, told: {key}))), isEmpty);
  });

  group('an invoice', () {
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);

    test('counts net unless it is voided or only regroups others', () {
      expect(soldByInvoice([_invoice()], day).single.services, 1000);
      expect(soldByInvoice([_invoice(voided: true), _invoice(regroups: true)], day), isEmpty);
    });

    test('that does not say what it sold counts as services and says how much', () {
      final sold = soldByInvoice([_invoice(lines: const [InvoiceLine(label: 'Old', amountCents: 1000)])], day).single;
      expect((sold.goods, sold.services, sold.unsaid), (0, 1000, 1000));
    });

    test('of the last minute of the year stays in it, one of the first minute of the next does not', () {
      final sold = soldByInvoice([_invoice(on: DateTime(2026, 12, 31, 23, 59)), _invoice(on: DateTime(2027, 1, 1, 0, 1))], day);
      expect(_turnover(_de, sold).turnoverMinor, 1000);
    });
  });
}
