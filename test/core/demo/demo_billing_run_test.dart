// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo issues invoices by itself by the server's rule: the months due for 0, 1, 3 and 28 days before the month, a day
// left out made up while the month lasts, once per customer and month, whoever is paused or has no address left out without
// stopping anybody, and the figures of the day.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/money/demo_billing_run.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/seed/demo_newcomers_seed.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

/// Three customers with a monthly fee, the one in the middle without an address, and a calendar the test turns.
class _Business {
  _Business({int days = 3, DateTime? lookedThrough}) {
    money.billingRules = BillingRules(subscriptionAdvanceDays: days, usageAuto: false);
    for (final m in customers) {
      for (final p in ['2026-12', '2027-01', '2027-02', '2027-03']) {
        money.invoiceQueries.buyers.months['${m.id}|$p'] = Statement(
          period: p,
          subscriptionPct: 50,
          feeCents: 10000,
          includedHalfDays: 0,
          openDays: 0,
          usedHalfDays: 0,
          extraHalfDays: 0,
          overageCents: 0,
          creditsCents: 0,
          balanceCents: 0,
        );
      }
    }
    money.invoiceQueries.buyers.missing = (id) => withoutAddress.contains(id) ? const ['buyer_address'] : const [];
    money.billingRun
      ..lookedThrough = lookedThrough
      ..source = (customers: () => customers, name: (id) => id, today: () => today, features: () => features);
  }

  final money = DemoMoney();
  final withoutAddress = {'b'};
  Set<WorkspaceFeature> features = {WorkspaceFeature.invoicing, WorkspaceFeature.subscriptionInvoices};
  DateTime today = DateTime(2027);
  List<Member> customers = [for (final id in ['a', 'b', 'c']) _member(id)];

  /// The run of [day]; answers how many invoices it issued.
  Future<int> run(DateTime day) {
    today = day;
    return money.billing.sweepBillingInvoices('ws-1');
  }

  /// Who has an invoice of which month.
  Set<String> get issued => {for (final i in money.invoices) '${i.memberId} ${i.period} ${i.kind.name}'};

  /// The rows as whoever issues invoices reads them.
  Future<List<String>> rows() async => [
    for (final r in (await money.billing.fetchRunOverview('ws-1')).notIssued)
      '${r.memberId} ${r.period} ${r.reason.wire} ${r.detail.join(',')}',
  ];
}

/// The customer [id], here since [joined].
Member _member(String id, {MemberStatus status = MemberStatus.active, DateTime? joined}) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: '',
  isAdmin: false,
  isOwner: false,
  status: status,
  subscriptionPct: 50,
  joinedAt: joined ?? DateTime(2026),
);

void main() {
  test('every month of three years comes up once, on its day or on the first day after five left out', () {
    for (final days in [0, 1, 3, 28]) {
      for (final leftOut in [0, 5]) {
        final asked = <String>[];
        var looked = DateTime(2026, 12, 2);
        for (var d = DateTime(2026, 12, 3); d.isBefore(DateTime(2030)); d = DateTime(d.year, d.month, d.day + 1)) {
          // the days around the day of a month on which no run takes place
          final around = [for (var k = -(leftOut ~/ 2); k <= leftOut ~/ 2; k++) DateTime(d.year, d.month, d.day + k + days)];
          if (leftOut > 0 && around.any((x) => x.day == 1)) continue;
          asked.addAll(demoBillingPeriodsDue(d, days, looked).where((p) => !asked.contains(p)));
          looked = d;
        }
        expect(
          asked.where((p) => p.compareTo('2027-01') >= 0 && p.compareTo('2030-01') < 0),
          hasLength(36),
          reason: '$days days in advance, $leftOut left out',
        );
      }
    }
    expect(demoBillingPeriodsDue(DateTime(2027), 0, DateTime(2026, 12, 31)), ['2027-01']);
    expect(demoBillingPeriodsDue(DateTime(2027), 0, DateTime(2027)), isEmpty, reason: 'looked at already');
    expect(demoBillingPeriodsDue(DateTime(2028, 2), 28, DateTime(2028, 1, 31)), isEmpty, reason: '2 February in a leap year');
    expect(demoBillingPeriodsDue(DateTime(2027, 5, 20), 3, DateTime(2027, 2, 2)), ['2027-05'], reason: 'never the past');
  });

  test('0 days: the first of the month issues it, once, and the one without an address stops nobody', () async {
    final b = _Business(days: 0, lookedThrough: DateTime(2026, 12, 30));
    expect(await b.run(DateTime(2026, 12, 31)), 0);
    expect(await b.run(DateTime(2027)), 2);
    expect(b.issued, {'a 2027-01 subscription', 'c 2027-01 subscription'});
    expect(await b.rows(), ['b 2027-01 customer_details_missing buyer_address']);
    expect(await b.run(DateTime(2027)), 0, reason: 'run twice');
    final last = (await b.money.billing.fetchRunOverview('ws-1')).lastRun!;
    expect((last.issued, last.notIssued), (2, 1), reason: 'the figures of the day stay');

    b.withoutAddress.clear();
    expect(await b.run(DateTime(2027, 1, 9)), 1, reason: 'tried again while the month lasts');
    expect(await b.rows(), isEmpty);
    expect(await b.run(DateTime(2027, 1, 10)), 0);
    expect((await b.money.billing.fetchRunOverview('ws-1')).lastRun!.issued, 0, reason: 'a new day counts anew');
  });

  test('1 and 28 days: from that day on, and a day left out is made up while the month lasts', () async {
    final one = _Business(days: 1, lookedThrough: DateTime(2026, 12, 29))..withoutAddress.clear();
    expect(await one.run(DateTime(2026, 12, 30)), 0);
    expect(await one.run(DateTime(2027, 1, 4)), 3, reason: 'the 31st and the first were left out');
    final early = _Business(days: 28, lookedThrough: DateTime(2026, 12, 3))..withoutAddress.clear();
    expect(await early.run(DateTime(2027, 1, 3)), 3, reason: 'January, whose day was 4 December');
    expect(await early.run(DateTime(2027, 1, 4)), 3, reason: 'February from 4 January');
    expect(early.issued, contains('a 2027-02 subscription'));
  });

  test('nothing for a month before, nothing while it is off, and switched on in the month it makes up nothing', () async {
    final b = _Business(days: 0)..withoutAddress.clear();
    expect(await b.run(DateTime(2027, 1, 15)), 0, reason: 'the first run starts on its own day');
    b.money.billingRules = const BillingRules(subscriptionAuto: false, subscriptionAdvanceDays: 0, usageAuto: false);
    expect(await b.run(DateTime(2027, 2)), 0);
    b.money.billingRules = const BillingRules(subscriptionAdvanceDays: 0, usageAuto: false);
    expect(await b.run(DateTime(2027, 2, 2)), 0);
    b.features = {WorkspaceFeature.invoicing};
    expect(await b.run(DateTime(2027, 3)), 0, reason: 'the feature is off');
  });

  test('paused, joined in the month, voided: no invoice, no row', () async {
    final b = _Business(days: 0, lookedThrough: DateTime(2026, 12, 31))
      ..customers = [
        _member('a', status: MemberStatus.paused),
        _member('b', joined: DateTime(2027, 1, 2)),
        _member('c'),
      ];
    await b.money.invoiceCommands.createInvoice(
      workspaceId: 'ws-1', memberId: 'c', period: '2027-01', kind: InvoiceKind.subscription);
    await b.money.invoiceCommands.voidInvoice(b.money.invoices.single.id);
    expect(await b.run(DateTime(2027, 1, 3)), 0);
    expect(b.money.invoices, hasLength(1));
    expect(await b.rows(), isEmpty);
  });

  test('a row goes with a pause and with the end of its month', () async {
    final b = _Business(days: 0, lookedThrough: DateTime(2026, 12, 31));
    await b.run(DateTime(2027));
    expect(await b.rows(), hasLength(1));
    b.customers = [_member('a'), _member('b', status: MemberStatus.paused), _member('c')];
    expect(await b.rows(), isEmpty);
    b
      ..customers = [_member('a'), _member('b'), _member('c')]
      ..today = DateTime(2027, 2, 3);
    expect(await b.rows(), isEmpty);
  });

  test('the reference business: opening the app issues nothing new, and with the address the run issues it', () async {
    final f = DemoFixture.build();
    final before = f.money.invoices.length;
    expect(await f.money.billing.sweepBillingInvoices('ws-1'), 0);
    expect(f.money.invoices, hasLength(before));
    final row = (await f.money.billing.fetchRunOverview('ws-1')).notIssued.single;
    expect((row.memberId, row.name, row.detail.single), (demoStudioNord, 'Studio Nord', 'buyer_address'));
    f.money.invoiceQueries.buyers.missing = null;
    expect(await f.money.billing.sweepBillingInvoices('ws-1'), 1);
    expect(f.money.invoices.first.memberId, demoStudioNord);
    expect((await f.money.billing.fetchRunOverview('ws-1')).notIssued, isEmpty);
  });
}
