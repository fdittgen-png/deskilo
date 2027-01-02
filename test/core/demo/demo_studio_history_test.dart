// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Studio Brighton's years behind it agree with themselves: one week written by hand gives the figures anybody can add up,
// the same functions count the whole span, and every class, place, pass and invoice of the span keeps the studio's rules,
// on an ordinary day and on the days a calendar goes wrong.
import 'package:deskilo/core/demo/data/demo_class_week.dart';
import 'package:deskilo/core/demo/data/demo_money.dart'
    show demoBrightonClasses, demoStudioPilatesMatId, demoStudioYogaFlowId;
import 'package:deskilo/core/demo/data/demo_sessions.dart' show DemoDeskStore;
import 'package:deskilo/core/demo/data/fixture_clock.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart' show demoFirstSpaceId, demoStudioSpaceId;
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_class_bookings.dart' show demoInversionsNext, demoInversionsServiceId, demoSessionIdOf;
import 'package:deskilo/core/demo/seed/demo_course_features.dart';
import 'package:deskilo/core/demo/seed/demo_session_facts.dart' show demoSessionCancelHours, demoStudioMovedFriday;
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' 
    show demoSessionProducts, demoSessionTimetable, demoStudioHeldBy, demoStudioKindOf, demoStudioUseId;
import 'package:deskilo/core/demo/seed/demo_studio_activities.dart' show demoStudioFrenchClassId;
import 'package:deskilo/core/demo/seed/demo_studio_course.dart' show demoStudioCourseServiceId;
import 'package:deskilo/core/demo/seed/demo_studio_history_seed.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/providers/customer_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/recorded_payments_providers.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:deskilo/features/workspace/providers/customer_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/demo_studio_written_week.dart';

/// The bank holidays of England that fall on a weekday, as published, for every year a span below touches.
final _bankHolidays = {
  for (final (year, days) in const [
    (2023, [(1, 2), (4, 7), (4, 10), (5, 1), (5, 8), (5, 29), (8, 28), (12, 25), (12, 26)]),
    (2024, [(1, 1), (3, 29), (4, 1), (5, 6), (5, 27), (8, 26), (12, 25), (12, 26)]),
    (2025, [(1, 1), (4, 18), (4, 21), (5, 5), (5, 26), (8, 25), (12, 25), (12, 26)]),
    (2026, [(1, 1), (4, 3), (4, 6), (5, 4), (5, 25), (8, 31), (12, 25), (12, 28)]),
    (2027, [(1, 1), (3, 26), (3, 29), (5, 3), (5, 31), (8, 30), (12, 27), (12, 28)]),
    (2028, [(1, 3), (4, 14), (4, 17), (5, 1), (5, 29), (8, 28), (12, 25), (12, 26)]),
  ])
    for (final (month, day) in days) DateTime(year, month, day),
};

/// The day after [day], on the calendar.
DateTime _next(DateTime day) => DateTime(day.year, day.month, day.day + 1);

/// The Monday of the week of [day].
DateTime _monday(DateTime day) => DateTime(day.year, day.month, day.day - day.weekday + 1);

/// Whether the studio gives no class on [day], as the brief of its calendar says it: a bank holiday, the days from
/// Christmas to New Year, or its yearly training day, the first Wednesday of September.
bool _closed(DateTime day) =>
    _bankHolidays.contains(day) ||
    (day.month == 12 && day.day >= 25) ||
    (day.month == 9 && day.weekday == DateTime.wednesday && day.day <= 7);

/// The minutes from [a] to [b] on the studio's clock.
int _minutes(DemoStudioMoment a, DemoStudioMoment b) =>
    DateTime.utc(b.day.year, b.day.month, b.day.day).difference(DateTime.utc(a.day.year, a.day.month, a.day.day)).inDays *
        Duration.minutesPerDay +
    b.minute -
    a.minute;

/// What holds for every studio week, written or made: places, people, passes, cancellations and money.
void _keepsTheRules(DemoStudioHistory h) {
  final people = {for (final c in h.customers) c.id: c};
  expect(people, hasLength(h.customers.length), reason: 'one id for each customer');
  final sales = h.sales.toSet();
  for (final c in h.classes) {
    final places = h.bookings.where((b) => b.held == c).toList();
    final people = {for (final b in places) b.customerId};
    expect(people, hasLength(places.length), reason: '${c.id}: nobody twice');
    expect(places.where((b) => b.outcome.takesPlace).length, lessThanOrEqualTo(c.places), reason: '${c.id} is not fuller');
  }
  for (final b in h.bookings) {
    final who = people[b.customerId];
    final why = '${b.held.id} ${b.customerId}';
    expect(who, isNotNull, reason: why);
    expect(who!.joined.isAfter(b.booked.day), isFalse, reason: '$why: booked by somebody who had joined');
    expect(who.left?.isBefore(b.held.day) ?? false, isFalse, reason: '$why: still a customer');
    expect(_minutes(b.booked, b.held.start), greaterThan(0), reason: '$why: booked before it starts');
    final cancelled = b.cancelled;
    expect(cancelled != null, b.outcome.isCancelled, reason: why);
    if (cancelled != null) {
      final ahead = _minutes(cancelled, b.held.start);
      expect(_minutes(b.booked, cancelled), greaterThanOrEqualTo(0), reason: '$why: cancelled after it was booked');
      expect(ahead, greaterThan(0), reason: why);
      expect(
        b.outcome,
        ahead >= demoSessionCancelHours * 60 ? DemoStudioOutcome.cancelledInTime : DemoStudioOutcome.cancelledLate,
        reason: why,
      );
    }
    final sale = b.paidBy;
    if (sale == null) {
      expect(b.outcome, DemoStudioOutcome.cancelledInTime, reason: '$why: every place taken is paid for by something');
      expect((b.taken, b.givenBack), (0, 0), reason: why);
      continue;
    }
    expect(sales, contains(sale), reason: why);
    expect(b.taken, 1, reason: why);
    expect(b.givenBack, b.outcome == DemoStudioOutcome.cancelledInTime ? 1 : 0, reason: why);
    expect(sale.customerId, b.customerId, reason: '$why: with what they bought themselves');
    expect(sale.day.isAfter(b.held.day), isFalse, reason: '$why: bought before it is used');
    expect(sale.validUntil.isBefore(b.held.day), isFalse, reason: '$why: valid that day');
    if (sale.kind == DemoStudioSaleKind.single) {
      expect((sale.serviceId, sale.day), (b.held.serviceId, b.held.day), reason: why);
    } else {
      final paid = h.invoiceOf(sale).paidOn;
      expect(paid != null && !paid.isAfter(b.held.day), isTrue, reason: '$why: paid before it is used');
    }
  }
  // a membership gives two classes a week and not a third
  final weeks = <(DemoStudioSale, DateTime), int>{};
  for (final b in h.bookings) {
    if (b.paidBy case final sale? when sale.kind == DemoStudioSaleKind.membership) {
      weeks.update((sale, _monday(b.held.day)), (n) => n + b.used, ifAbsent: () => b.used);
    }
  }
  expect(weeks.values.where((n) => n > 2), isEmpty);
  // what was sold is used, left or run out
  var sold = 0, used = 0, left = 0, ranOut = 0;
  for (final s in h.sales) {
    final sessions = s.sessions;
    if (sessions == null) continue;
    final b = h.balanceOf(s);
    expect(b.used, h.bookings.where((x) => x.paidBy == s).fold(0, (n, x) => n + x.taken - x.givenBack), reason: s.id);
    expect(b.used, inInclusiveRange(0, sessions), reason: '${s.id}: within its sessions');
    expect(b.used + b.left + b.ranOut, sessions, reason: s.id);
    expect(s.validUntil.isBefore(h.today) ? b.left : b.ranOut, 0, reason: s.id);
    sold += sessions;
    used += b.used;
    left += b.left;
    ranOut += b.ranOut;
  }
  final all = h.balance();
  expect((all.sold, all.used, all.left, all.ranOut), (sold, used, left, ranOut));
  expect(all.sold, all.used + all.left + all.ranOut);
  // one invoice for each sale, of its amount and its day, numbered in the order of the days
  expect(h.invoices, hasLength(h.sales.length));
  expect({for (final i in h.invoices) i.sale}, sales);
  expect({for (final i in h.invoices) i.number}, hasLength(h.invoices.length));
  final counted = <int, int>{};
  for (final (at, i) in h.invoices.indexed) {
    expect((i.totalMinor, i.issuedOn, i.currency), (i.sale.priceMinor, i.sale.day, 'GBP'));
    if (at > 0) expect(h.invoices[at - 1].issuedOn.isAfter(i.issuedOn), isFalse, reason: i.number);
    final n = counted.update(i.issuedOn.year, (n) => n + 1, ifAbsent: () => 1);
    expect(i.number, demoStudioInvoiceNumber(i.issuedOn.year, n), reason: 'no gap in the series of the year');
    final paid = i.paidOn;
    if (paid != null) {
      expect(paid.isBefore(i.issuedOn), isFalse, reason: i.number);
      expect(paid.isBefore(h.today), isTrue, reason: '${i.number}: nothing is paid ahead');
    }
  }
  final count = h.count();
  expect(count.invoicedMinor, count.paidMinor + count.openMinor);
  expect(count.invoicedMinor, count.singleSalesMinor + count.membershipsMinor);
  expect(count.taken, count.came + count.missed + count.cancelledLate);
}

/// Nobody waits for a class with a free place: the places of each class played back in the order they were taken and
/// given back, somebody waits only while it is full, and the first to wait takes the place that comes free.
void _nobodyWaitsBesideAFreePlace(DemoStudioHistory h) {
  for (final c in h.classes) {
    final waits = h.waits.where((w) => w.held == c).toList();
    if (waits.isEmpty) continue;
    final places = h.bookings.where((b) => b.held == c).toList();
    // how many hold a place just after [ahead] minutes before the class
    int holding(int ahead) => places.where((b) {
      final from = _minutes(b.placed, c.start);
      final until = b.outcome == DemoStudioOutcome.cancelledInTime ? _minutes(b.cancelled!, c.start) : -1;
      return from >= ahead && until < ahead;
    }).length;
    for (final w in waits) {
      final from = _minutes(w.since, c.start);
      expect(holding(from), c.places, reason: '${c.id}: full when ${w.customerId} asked');
      final got = places.where((b) => b.customerId == w.customerId).singleOrNull;
      expect(got != null, w.placed, reason: c.id);
      if (got == null) {
        expect(places.where((b) => b.outcome.takesPlace), hasLength(c.places), reason: '${c.id}: full to the end');
      } else {
        expect(got.fromWaitingList, isTrue);
        expect(
          places.where((b) => b.outcome == DemoStudioOutcome.cancelledInTime).map((b) => _minutes(b.cancelled!, got.placed)),
          contains(0),
          reason: '${c.id}: ${w.customerId} took a place somebody gave back',
        );
      }
    }
  }
  expect(h.bookings.where((b) => b.fromWaitingList).length, h.waits.where((w) => w.placed).length);
}

/// The Demo's [fixture] looking at Studio Brighton as Ada, who owns it, with everything the invoicing page reads answered.
Future<ProviderContainer> _studioOf(DemoFixture fixture) async {
  fixture.revealStudio(); // the Demo's link to the studio opens it
  final studio = fixture.workspaces.workspaces.firstWhere((w) => w.id == demoStudioSpaceId);
  final container = ProviderContainer(
    overrides: [...demoOverrides(fixture), currentWorkspaceProvider.overrideWith((ref) async => studio)],
  );
  addTearDown(container.dispose);
  await container.read(currentWorkspaceProvider.future);
  container.read(enabledFeaturesSyncProvider);
  await container.read(enabledFeaturesProvider.future);
  for (final keep in [
    container.listen(invoiceMatchesProvider, (_, _) {}),
    container.listen(invoiceRemindersProvider, (_, _) {}),
    container.listen(invoiceTransmissionsProvider, (_, _) {}),
    container.listen(eventsProvider, (_, _) {}),
    container.listen(dunningHoldsProvider, (_, _) {}),
    container.listen(myMemberProvider, (_, _) {}),
    container.listen(invoicingReaderProvider, (_, _) {}),
  ]) {
    addTearDown(keep.close);
  }
  await container.read(invoiceMatchesProvider.future);
  await container.read(invoiceRemindersProvider.future);
  await container.read(invoiceTransmissionsProvider.future);
  await container.read(eventsProvider.future);
  await container.read(dunningHoldsProvider.future);
  await container.read(myMemberProvider.future);
  return container;
}

void main() {
  group('the written week', () {
    final week = demoStudioWrittenWeek();

    test('is 52 places offered, 39 taken: 36 came, 2 did not, 1 cancelled late', () {
      final count = week.count();
      expect(week.classes, hasLength(5));
      expect(count.offered, 52);
      expect(count.taken, 39);
      expect(count.came, 36);
      expect(count.missed, 2);
      expect(count.cancelledLate, 1);
      expect(count.cancelledInTime, 0);
      expect(week.waits, isEmpty);
    });

    test('sells 660.00 once and one membership of 59.00: 719.00 on its invoices', () {
      final count = week.count();
      expect(count.singleSalesMinor, 66000);
      expect(count.membershipsMinor, 5900);
      expect(count.invoicedMinor, 71900);
      expect(week.sales.where((s) => s.kind == DemoStudioSaleKind.membership), hasLength(1));
      // three passes 360.00, two trials 30.00, twelve classes of Yoga Flow 144.00 and nine of Pilates Mat 126.00
      int of(DemoStudioSaleKind kind, [String? service]) => week.sales
          .where((s) => s.kind == kind && (service == null || s.serviceId == service))
          .fold(0, (sum, s) => sum + s.priceMinor);
      expect(of(DemoStudioSaleKind.pass), 36000);
      expect(of(DemoStudioSaleKind.trial), 3000);
      expect(of(DemoStudioSaleKind.single, demoStudioYogaFlowId), 14400);
      expect(of(DemoStudioSaleKind.single, demoStudioPilatesMatId), 12600);
    });

    test('keeps the studio\'s rules, at today\'s prices', () {
      _keepsTheRules(week);
      final prices = demoStudioPriceList(kTestNow).last;
      for (final s in week.sales) {
        expect(s.priceMinor, prices.of(s.kind, s.serviceId), reason: s.id);
      }
    });
  });

  test('the prices rise at least twice and end at what the studio asks today', () {
    final list = demoStudioPriceList(kTestNow);
    expect(list.length, greaterThanOrEqualTo(3));
    for (final (at, p) in list.indexed.skip(1)) {
      final before = list[at - 1];
      expect(p.from.isAfter(before.from), isTrue);
      expect(p.from.isBefore(kTestNow), isTrue);
      for (final service in [demoStudioYogaFlowId, demoStudioPilatesMatId]) {
        expect(p.of(DemoStudioSaleKind.single, service), greaterThan(before.of(DemoStudioSaleKind.single, service)));
      }
      expect(p.of(DemoStudioSaleKind.pass), greaterThan(before.of(DemoStudioSaleKind.pass)));
    }
    final products = demoSessionProducts[demoStudioSpaceId]!;
    int product(String id) => products.singleWhere((p) => p.id == id).priceMinor;
    expect(list.last.of(DemoStudioSaleKind.pass), product('demo-studio-product-ten'));
    expect(list.last.of(DemoStudioSaleKind.trial), product('demo-studio-product-trial'));
    expect(list.last.of(DemoStudioSaleKind.membership), 5900);
    for (final c in demoBrightonClasses) {
      expect(list.last.of(DemoStudioSaleKind.single, c.id), c.priceCents);
    }
  });

  for (final (name, now) in [
    ('the day of the tests', kTestNow),
    ('a leap day', DateTime(2028, 2, 29)),
    ('a 1 January', DateTime(2027)),
    ('a 31 March', DateTime(2026, 3, 31)),
    ('a 26 October', DateTime(2026, 10, 26)),
    ('a 31 December', DateTime(2026, 12, 31)),
  ]) {
    group('the span behind $name', () {
      final today = DateTime(now.year, now.month, now.day);
      final h = demoStudioHistory(now);

      test('gives every class of the timetable on every open day, and no other', () {
        final entries = {
          for (final e in demoSessionTimetable(today)[demoStudioSpaceId]!)
            // nobody had asked for the class on request before the days that come, and the French is still to start
            if (!const {demoStudioCourseServiceId, demoInversionsServiceId, demoStudioFrenchClassId}.contains(e.serviceId))
              e.weekday: e,
        };
        expect(entries, hasLength(5));
        final open = [
          for (var d = DateTime(today.year - 3); d.isBefore(today); d = _next(d))
            if (entries.containsKey(d.weekday) && !_closed(d)) d,
        ];
        expect([for (final c in h.classes) c.day], open);
        for (final c in h.classes) {
          final e = entries[c.day.weekday]!;
          expect(
            (c.entryId, c.serviceId, c.startMinute, c.minutes, c.places),
            (e.id, e.serviceId, e.startMinute, e.durationMinutes, e.capacity),
          );
        }
      });

      test('keeps the studio\'s rules for every place, pass and invoice', () {
        _keepsTheRules(h);
        _nobodyWaitsBesideAFreePlace(h);
      });

      test('shows everything that happens in a studio', () {
        for (final outcome in DemoStudioOutcome.values) {
          expect(h.bookings.where((b) => b.outcome == outcome), isNotEmpty, reason: outcome.name);
        }
        for (final kind in DemoStudioSaleKind.values) {
          expect(h.sales.where((s) => s.kind == kind), isNotEmpty, reason: kind.name);
        }
        expect(h.waits.where((w) => w.placed), isNotEmpty);
        expect(h.waits.where((w) => !w.placed), isNotEmpty);
        expect(h.balance().left, greaterThan(0));
        expect(h.balance().ranOut, greaterThan(0));
        expect(h.count().openMinor, greaterThan(0));
        expect(h.invoices.length, lessThanOrEqualTo(700));
      });

      test('has a trial for a first class only', () {
        for (final s in h.sales.where((s) => s.kind == DemoStudioSaleKind.trial)) {
          final attended = h.bookings.where((b) => b.customerId == s.customerId && b.used > 0);
          expect(attended.first.paidBy, s, reason: s.id);
          expect(h.sales.where((o) => o.customerId == s.customerId && o.kind == s.kind), hasLength(1));
        }
      });

      test('keeps for every sale the price of its day', () {
        final list = demoStudioPriceList(now);
        for (final s in h.sales) {
          final price = list.lastWhere((p) => !p.from.isAfter(s.day));
          expect(s.priceMinor, price.of(s.kind, s.serviceId), reason: s.id);
        }
        expect({for (final s in h.sales) if (s.kind == DemoStudioSaleKind.pass) s.priceMinor}, hasLength(list.length));
      });

      test('grows from a few people to about the written week', () {
        final weeks = [
          for (var d = _monday(DateTime(today.year - 3, 1, 8)); _next(d).isBefore(_monday(today)); d = DateTime(d.year, d.month, d.day + 7))
            h.count(from: d, until: DateTime(d.year, d.month, d.day + 6)),
        ].where((c) => c.offered == 52).toList();
        double mean(Iterable<DemoStudioCount> of) => of.fold(0, (n, c) => n + c.taken) / of.length;
        expect(mean(weeks.take(8)), lessThan(13));
        expect(mean(weeks.skip(weeks.length - 8)), inInclusiveRange(33, 45));
      });

      test('adds up month by month to the sums of the span', () {
        final months = [
          for (var m = DateTime(today.year - 3); m.isBefore(today); m = DateTime(m.year, m.month + 1))
            h.count(from: m, until: DateTime(m.year, m.month + 1, 0)),
        ];
        int sum(int Function(DemoStudioCount) of) => months.fold(0, (n, c) => n + of(c));
        final all = h.count();
        for (final (what, of) in <(String, int Function(DemoStudioCount))>[
          ('offered', (c) => c.offered),
          ('taken', (c) => c.taken),
          ('came', (c) => c.came),
          ('missed', (c) => c.missed),
          ('cancelled late', (c) => c.cancelledLate),
          ('cancelled in time', (c) => c.cancelledInTime),
          ('sold once', (c) => c.singleSalesMinor),
          ('memberships', (c) => c.membershipsMinor),
          ('invoiced', (c) => c.invoicedMinor),
          ('paid', (c) => c.paidMinor),
          ('open', (c) => c.openMinor),
          ('received', (c) => c.receivedMinor),
        ]) {
          expect(sum(of), of(all), reason: what);
        }
        expect(all.receivedMinor, all.paidMinor, reason: 'all that was paid came in within the span');
      });

      test('is the same twice', () {
        expect(demoStudioHistory(now).lines(), h.lines());
      });
    });
  }

  test('the customers are the studio\'s own and people nobody else in the Demo is', () {
    final people = demoStudioCustomers(kTestNow);
    expect(people.length, inInclusiveRange(18, 24));
    expect(
      people.map((c) => (c.id, c.name)),
      containsAll([('brighton-customer-hughes', 'Ellie Hughes'), ('brighton-customer-shah', 'Priya Shah')]),
    );
    expect(people.every((c) => c.id.startsWith('brighton-customer-')), isTrue);
    expect(people.where((c) => c.left != null), isNotEmpty);
    expect(people.where((c) => c.left == null).length, greaterThan(10));
  });

  group('in the Demo', () {
    // ten in the morning in Paris, nine in Brighton, on the day of the tests
    final fixture = DemoFixture.build(now: DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, 8));
    final facts = demoStudioHistory(kTestNow);

    /// The invoices of the history among those the studio's page lists.
    Future<List<Invoice>> listed(ProviderContainer studio) async => [
      for (final i in await studio.read(invoicesProvider.future))
        if (i.number.startsWith('SBC-')) i,
    ];

    test('its customers are members of the studio, and who left has left', () async {
      final studio = await _studioOf(fixture);
      final members = {for (final m in await studio.read(workspaceMembersProvider.future)) m.id: m};
      final names = fixture.space(DemoSpaceKey.studio).workspaces.memberNames;
      for (final c in facts.customers) {
        expect(members[c.id]?.status, c.left == null ? MemberStatus.active : MemberStatus.exited, reason: c.name);
        expect(members[c.id]!.joinedAt, c.joined, reason: c.name);
        expect(names[c.id], c.name);
      }
      expect(members.values.map((m) => m.id).toSet(), hasLength(members.length));
    });

    test('its invoices page lists one invoice for each sale, beside the course and the rooms', () async {
      final studio = await _studioOf(fixture);
      final books = await listed(studio);
      expect(
        books.map((i) => (i.number, i.memberId, i.totalCents, i.currency)),
        unorderedEquals(facts.invoices.map((i) => (i.number, i.sale.customerId, i.totalMinor, 'GBP'))),
      );
      for (final i in books) {
        expect(i.lines.fold(0, (sum, l) => sum + l.amountCents), i.totalCents, reason: i.number);
        expect(i.title, isNotEmpty);
      }
      final all = await studio.read(invoicesProvider.future);
      expect({for (final i in all) i.number}, hasLength(all.length), reason: 'no number twice');
      expect(all.map((i) => i.number), containsAll(['SB-2026-0001', 'SB-2026-0002']), reason: 'their own series');
      final owed = studio.read(invoicingReaderProvider).read(books).fold(0, (int sum, r) => sum + r.openMinor);
      expect(owed, facts.count().openMinor);
    });

    for (final (name, from, until) in [
      ('one month', DateTime(2026, 3), DateTime(2026, 3, 31)),
      ('the whole span', DateTime(2023), DateTime(2026, 5, 12)),
    ]) {
      test('its invoices, its payments and its analysis give the sums of the facts for $name', () async {
        final studio = await _studioOf(fixture);
        final count = facts.count(from: from, until: until);
        expect(count.invoicedMinor, greaterThan(0));
        final inside = [
          for (final i in await listed(studio))
            if (!i.issuedAt.isBefore(from) && i.issuedAt.isBefore(_next(until))) i,
        ];
        expect(inside.fold(0, (sum, i) => sum + i.totalCents), count.invoicedMinor);
        final matches = await studio.read(invoiceMatchesProvider.future);
        expect(inside.fold(0, (sum, i) => sum + (matches[i.id]?.paidCents ?? 0)), count.paidMinor);
        final window = (workspaceId: demoStudioSpaceId, from: from, to: until);
        final received = await studio.read(receivedPaymentsProvider(window).future);
        expect(received.fold(0, (sum, p) => sum + p.minor), count.receivedMinor);
        expect(received.map((p) => p.currency).toSet(), {'GBP'});
        final summary = await studio
            .read(financeKpiRepositoryProvider)
            .summary(
              demoStudioSpaceId,
              fromMonth: yearMonth(from.year, from.month),
              toMonth: yearMonth(until.year, until.month),
            );
        expect(summary.collectedMinor, count.receivedMinor);
        // every invoice of the months, whoever it is for: what the studio sold, and the rooms and the course beside it
        final monthEnd = DateTime(until.year, until.month + 1, 0);
        final others = [
          for (final i in await studio.read(invoicesProvider.future))
            if (!i.number.startsWith('SBC-') && !i.issuedAt.isBefore(from) && i.issuedAt.isBefore(_next(monthEnd)))
              i.totalCents,
        ];
        expect(summary.invoicedMinor, others.fold(count.invoicedMinor, (sum, cents) => sum + cents));
        // how the customers pay, by the day their invoices were due: every invoice of the history, the rooms and the course
        final paying = await studio
            .read(customerKpiRepositoryProvider)
            .quality(
              demoStudioSpaceId,
              fromMonth: yearMonth(from.year, from.month),
              toMonth: yearMonth(until.year, until.month),
            );
        final due = facts.invoices.where((i) {
          final on = DateTime(i.issuedOn.year, i.issuedOn.month, i.issuedOn.day + demoStudioPaysWithin);
          return !on.isBefore(from) && !on.isAfter(monthEnd);
        });
        expect(
          paying.cohorts.values.fold<int>(0, (sum, c) => sum + c.minor!),
          due.fold(others.fold(0, (sum, cents) => sum + cents), (sum, i) => sum + i.totalMinor),
        );
      });
    }

    test('the page of its analysis shows last month as the facts have it', () async {
      final studio = await _studioOf(fixture);
      final count = facts.count(from: DateTime(2026, 4), until: DateTime(2026, 4, 30));
      final collected = biModuleResultProvider(
        demoStudioSpaceId,
        'finance.collected',
        const BiQueryContext(period: BiPeriodRef.relative(-1)),
      );
      final keep = studio.listen(collected, (_, _) {});
      addTearDown(keep.close);
      final shown = await studio.read(collected.future);
      expect(count.receivedMinor, greaterThan(0));
      expect(shown.total.current.numerator, count.receivedMinor);
    });

    test('each customer finds their own sums on their page', () async {
      final studio = await _studioOf(fixture);
      final now = studio.read(clockProvider).now();
      for (final c in facts.customers) {
        final mine = facts.invoices.where((i) => i.sale.customerId == c.id).toList();
        final books = [
          for (final i in await studio.read(memberInvoicesProvider(c.id).future))
            if (i.number.startsWith('SBC-')) i,
        ];
        expect(books.fold(0, (sum, i) => sum + i.totalCents), mine.fold(0, (sum, i) => sum + i.totalMinor), reason: c.name);
        // Ellie's place in the course is invoiced too, and still open
        final open = mine.where((i) => i.paidOn == null).fold(0, (sum, i) => sum + i.totalMinor);
        final others = [
          for (final i in await studio.read(memberInvoicesProvider(c.id).future))
            if (!i.number.startsWith('SBC-')) i.totalCents,
        ].fold(0, (int sum, cents) => sum + cents);
        final account = await studio.read(memberAccountProvider(c.id).future);
        expect(account.openTotalCents, open + others, reason: c.name);
        expect(account.creditCents, 0, reason: '${c.name}: every payment settled its invoice');
        final paid = [
          for (final e in await studio.read(memberLedgerProvider(c.id).future))
            if (e.kind == LedgerKind.credit) e.amountCents,
        ].fold(0, (int sum, cents) => sum + cents);
        expect(paid, mine.where((i) => i.paidOn != null).fold(0, (sum, i) => sum + i.totalMinor), reason: c.name);
        final statement = await studio.read(customerStatementReaderProvider).read(demoStudioSpaceId, c.id, now);
        expect(statement.currencies.fold(0, (sum, s) => sum + s.stillDueCents), open + others, reason: c.name);
        expect(statement.currencies.fold(0, (sum, s) => sum + s.unappliedCents), 0, reason: c.name);
      }
    });

    test('what its customers bought once leaves their month to be billed', () async {
      final studio = await _studioOf(fixture);
      for (final i in await listed(studio)) {
        final sale = facts.invoices.singleWhere((f) => f.number == i.number).sale;
        expect(i.period != null, sale.kind == DemoStudioSaleKind.membership, reason: i.number);
      }
      for (final period in ['2026-04', '2026-05']) {
        final proposed = await studio
            .read(invoiceQueriesProvider)
            .previewMonth(
              workspaceId: demoStudioSpaceId,
              period: period,
              memberIds: [for (final c in facts.customers) c.id],
            );
        expect(proposed.bills, isEmpty, reason: 'nothing they bought or paid is billed a second time in $period');
      }
    });

    test('is worked out when the studio is opened, and leaves the reference business as it was', () async {
      final fresh = DemoFixture.build(now: DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, 8));
      final money = fresh.space(DemoSpaceKey.home).money;
      final before = (money.invoices.length, money.ledger.length, money.invoiceMatchesStore.length);
      expect(fresh.builtSpaces, isNot(contains(DemoSpaceKey.studio)));
      expect(fresh.space(DemoSpaceKey.studio).money.invoices.length, greaterThan(facts.invoices.length));
      expect((money.invoices.length, money.ledger.length, money.invoiceMatchesStore.length), before);
      expect(money.invoices.where((i) => i.workspaceId == demoStudioSpaceId), isEmpty);
    });
  });

  test('Me lists the classes of the studio once its link was opened, and builds nothing of it before', () async {
    final fixture = DemoFixture.build(now: DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, 8));
    final home = fixture.workspaces.workspaces.firstWhere((w) => w.id == demoFirstSpaceId);
    final me = ProviderContainer(
      overrides: [...demoOverrides(fixture), currentWorkspaceProvider.overrideWith((ref) async => home)],
    );
    addTearDown(me.dispose);
    await me.read(currentWorkspaceProvider.future);
    Future<Set<String>> businesses() async => {
      for (final c in (await me.read(classDirectoryProvider(null)).read(0)).items) c.workspace,
    };
    expect(await businesses(), {demoFirstSpaceId});
    // their reservations of places are read from the same businesses
    await me.read(myReservationsRepositoryProvider).page(
      const MyReservationsSource(installationId: 'demo', workspaceIds: []),
      MyReservationsQuery(from: kTestNow, to: kTestNow.add(const Duration(days: 7))),
    );
    expect(fixture.builtSpaces, isNot(contains(DemoSpaceKey.studio)));
    fixture.revealStudio();
    expect(await businesses(), {demoFirstSpaceId, demoStudioSpaceId});
  });

  group('on the pages of the sessions', () {
    // a fixture of its own: these tests change what the desk keeps
    final now = DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day, 8);
    late DemoFixture fixture;
    late ProviderContainer studio;
    final facts = demoStudioHistory(kTestNow);
    String placeOf(DemoStudioBooking b) => '${b.held.id}-${b.customerId}';

    setUp(() async {
      fixture = DemoFixture.build(now: now);
      studio = await _studioOf(fixture);
      final keep = studio.listen(myPermissionsProvider, (_, _) {});
      addTearDown(keep.close);
    });

    group('the roster', () {
      test('has the same classes, times and open places at the first look as after the walk of the timetable', () async {
        final roster = studio.read(sessionRosterPortProvider) as InMemorySessionRoster;
        Set<(String, DateTime, int, int)> seen() => {
          for (final s in roster.sessions) (s.sessionId, s.startsAt, s.places.length, s.openPlaces.length),
        };
        final first = seen();
        final moved = demoSessionIdOf('demo-studio-$demoStudioYogaFlowId-${DateTime.friday}', demoStudioMovedFriday(demoDateOf(now)));
        expect(first.map((s) => s.$1), contains(moved), reason: 'the class moved to a Saturday is among the first');
        await roster.day(demoStudioSpaceId, from: now, to: now.add(const Duration(days: 1)), mine: false);
        expect(first, seen());
      });

      test('has every class of the years once, with who came and who did not, and nobody who cancelled', () async {
        final roster = studio.read(sessionRosterPortProvider) as InMemorySessionRoster;
        final today = DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day);
        final days = <String, SessionRoster>{};
        for (final s in roster.sessions) {
          if (!s.startsAt.isBefore(today) || s.sessionId.startsWith('demo-studio-course')) continue;
          expect(days.containsKey(s.sessionId), isFalse, reason: 'the class ${s.sessionId} is there twice');
          days[s.sessionId] = s;
        }
        // the day of the page has the same ones
        for (final c in facts.classes.reversed.take(8)) {
          final from = DateTime.utc(c.day.year, c.day.month, c.day.day);
          final day = await roster.day(demoStudioSpaceId, from: from, to: from.add(const Duration(days: 1)), mine: false);
          expect([for (final s in day) s.id], contains(c.id));
        }
        // the class on request has a date in the last week and no facts
        expect(days.keys.where((id) => !id.contains(demoInversionsServiceId)).toSet(), {for (final c in facts.classes) c.id});
        final byClass = <String, List<DemoStudioBooking>>{};
        for (final b in facts.bookings) {
          (byClass[b.held.id] ??= []).add(b);
        }
        for (final c in facts.classes.reversed.take(60)) {
          final r = await roster.roster(demoStudioSpaceId, c.id);
          expect(
            {for (final p in r.places) (p.memberId, p.state)},
            {
              for (final b in byClass[c.id] ?? const <DemoStudioBooking>[])
                if (b.outcome == DemoStudioOutcome.came)
                  (b.customerId, RosterPlaceState.attended)
                else if (b.outcome == DemoStudioOutcome.missed)
                  (b.customerId, RosterPlaceState.noShow),
            },
            reason: c.id,
          );
        }
      });

      test('a check-in corrected at the desk is so on the page of the customer and in their count', () async {
        final roster = studio.read(sessionRosterPortProvider) as InMemorySessionRoster;
        final missed = facts.bookings.lastWhere((b) => b.outcome == DemoStudioOutcome.missed);
        final desk = studio.read(deskCustomersPortProvider);
        Future<DeskCustomer> row() async => (await desk.read(demoStudioSpaceId)).customers
            .singleWhere((c) => c.memberId == missed.customerId);
        final before = (await row()).noShows!;
        final r = await roster.roster(demoStudioSpaceId, missed.held.id);
        roster.courses!.keep(r.withPlaces([
          for (final p in r.places)
            if (p.bookingId == placeOf(missed)) p.withState(RosterPlaceState.attended) else p,
        ]));
        expect((await row()).noShows, before - 1);
        final own = await studio.read(sessionBookingPortProvider).bookingsOf(demoStudioSpaceId, missed.customerId);
        expect(own.singleWhere((b) => b.id == placeOf(missed)).state, SessionBookingState.attended);
      });
    });

    test('a customer finds their classes with what became of each, the latest first, also one who left', () async {
      final desk = studio.read(deskCustomersPortProvider);
      final book = demoClassesOf(fixture.space(DemoSpaceKey.studio).money).book;
      for (final c in facts.customers) {
        final theirs = [for (final b in facts.bookings.reversed) if (b.customerId == c.id) b];
        final page = [
          for (final b in await desk.bookingsOf(demoStudioSpaceId, c.id))
            if (b.startsAt.isBefore(DateTime.utc(kTestNow.year, kTestNow.month, kTestNow.day))) b,
        ];
        expect([for (final b in page) b.id], [for (final b in theirs) placeOf(b)], reason: c.name);
        for (final (i, b) in theirs.indexed) {
          expect(
            (page[i].cancelled, page[i].cancelledLate, page[i].state),
            switch (b.outcome) {
              DemoStudioOutcome.came => (false, false, RosterPlaceState.attended),
              DemoStudioOutcome.missed => (false, false, RosterPlaceState.noShow),
              DemoStudioOutcome.cancelledLate => (true, true, RosterPlaceState.unknown),
              DemoStudioOutcome.cancelledInTime => (true, false, RosterPlaceState.unknown),
            },
          );
        }
        final own = {
          for (final s in book.mineOf(c.id, workspaceId: demoStudioSpaceId, workspaceName: 'Studio Brighton')) s.id,
        };
        expect(own, containsAll([for (final b in theirs) placeOf(b)]), reason: c.name);
      }
    });

    test('the customers table counts the facts, and names nobody of the reference business', () async {
      final table = (await studio.read(deskCustomersPortProvider).read(demoStudioSpaceId)).customers;
      final rows = {for (final c in table) c.memberId: c};
      for (final c in facts.customers) {
        final theirs = facts.bookings.where((b) => b.customerId == c.id);
        // the desk lists whom it may book: who left is not in it
        if (c.left != null) {
          expect(rows, isNot(contains(c.id)), reason: c.name);
          continue;
        }
        final row = rows[c.id]!;
        int count(DemoStudioOutcome o) => theirs.where((b) => b.outcome == o).length;
        expect((row.name, row.lateCancellations, row.noShows),
            (c.name, count(DemoStudioOutcome.cancelledLate), count(DemoStudioOutcome.missed)));
        final last = theirs.where((b) => b.outcome == DemoStudioOutcome.came).last.held;
        final visit = tz.TZDateTime.from(row.lastVisit!, tz.getLocation('Europe/London'));
        expect((DateTime(visit.year, visit.month, visit.day), visit.hour * 60 + visit.minute), (last.day, last.startMinute));
      }
      expect(rows.keys.where((id) => id.startsWith('demo-roster-') || id.startsWith('demo-regular-')), isEmpty);
    });

    group('what a customer holds', () {
      /// The passes of the facts that are not over, by the id of what is held.
      final open = {
        for (final s in facts.sales)
          if (demoStudioKindOf(s.kind) != null && !s.validUntil.isBefore(facts.today)) 'demo-held-${s.id}': s,
      };

      test('is every pass that is not over, with what the coming classes leave, and one figure on every page', () async {
        expect(open, isNotEmpty);
        final holdings = studio.read(sessionHoldingsPortProvider);
        final table = (await studio.read(deskCustomersPortProvider).read(demoStudioSpaceId)).customers;
        final found = <String>{};
        for (final c in facts.customers) {
          final held = (await holdings.holdingsOf(demoStudioSpaceId, c.id)).entitlements;
          for (final e in held) {
            final sale = open[e.id]!;
            found.add(e.id);
            final booked = facts.coming.where((p) => p.paidBy == sale).length;
            expect((e.sessionsLeft, e.validUntil, e.state),
                (facts.balanceOf(sale).left - booked, sale.validUntil, HeldState.active));
            expect(e.uses, hasLength(facts.balanceOf(sale).used + booked));
          }
          if (c.left != null) continue; // the desk lists nobody who left
          expect({for (final h in table.singleWhere((r) => r.memberId == c.id).holdings!) h.entitlementId: h.sessionsLeft},
              {for (final e in held) e.id: e.sessionsLeft}, reason: c.name);
        }
        expect(found, open.keys.toSet());
      });

      test('can be frozen, given back and sold again', () async {
        final sale = open.values.firstWhere((s) => s.kind == DemoStudioSaleKind.pass &&
            facts.bookings.any((b) => b.paidBy == s && b.used > 0) && facts.leftToBook(s)! > 0);
        final tasks = studio.read(deskTasksPortProvider);
        Future<HeldEntitlement> read() async => (await studio.read(sessionHoldingsPortProvider)
            .holdingsOf(demoStudioSpaceId, sale.customerId)).entitlements.singleWhere((e) => e.id == 'demo-held-${sale.id}');
        final before = await read();
        final from = DateTime(kTestNow.year, kTestNow.month, kTestNow.day + 1);
        await tasks.freeze(demoStudioSpaceId, requestId: 'f', entitlementId: before.id, from: from,
            to: DateTime(from.year, from.month, from.day + 6));
        final end = sale.validUntil;
        expect((await read()).validUntil, DateTime(end.year, end.month, end.day + 7));
        final past = facts.bookings.lastWhere((b) => b.paidBy == sale && b.used > 0);
        final back = await tasks.giveBack(demoStudioSpaceId, requestId: 'g', reason: 'The room was cold',
            useId: demoStudioUseId(past.held.id, sale.customerId));
        expect(back.sessionsLeft, before.sessionsLeft! + 1);
        await tasks.sell(demoStudioSpaceId, requestId: 's', holderId: sale.customerId, productId: 'demo-studio-product-ten');
        final all = (await studio.read(sessionHoldingsPortProvider).holdingsOf(demoStudioSpaceId, sale.customerId)).entitlements;
        expect(all.where((e) => e.state == HeldState.pending), hasLength(1));
      });

      test('waits for its payment while its invoice is open', () {
        final sale = open.values.first;
        final unpaid = DemoStudioHistory(today: facts.today, customers: facts.customers, classes: const [],
            bookings: const [], waits: const [], sales: [sale], invoices: [
          (sale: sale, number: 'SBC-1', issuedOn: sale.day, totalMinor: sale.priceMinor, currency: 'GBP', paidOn: null),
        ]);
        var paid = false;
        final store = DemoDeskStore(products: (_) async => const [], invoicesOn: () => true,
            invoice: (_, {required requestId, required holderId, required product, month}) async => '',
            today: () => facts.today, paid: (id) => id == 'demo-studio-invoice-SBC-1' && paid, history: unpaid)
          ..seed = (memberId, _) => demoStudioHeldBy(unpaid, memberId);
        expect(store.takeClass(sale.customerId), isNull, reason: 'a pass not paid pays for no class');
        expect(store.heldBy(sale.customerId).single.state, HeldState.pending);
        paid = true;
        expect(store.heldBy(sale.customerId).single.state, HeldState.active);
        expect(store.takeClass(sale.customerId)?.left, sale.sessions! - 1);
      });
    });

    group('the coming fortnight', () {
      test('is taken by customers who stayed, as many as before, with a class full and somebody waiting', () async {
        final classes = [
          for (final s in await studio.read(sessionBookingPortProvider).upcoming(demoStudioSpaceId, from: now,
              to: now.add(const Duration(days: 13))))
            if (!s.appointment && s.courseSeriesId == null && s.join != SessionJoinMode.request) s,
        ];
        final stay = {for (final c in facts.customers) if (c.left == null) c.id};
        final roster = studio.read(sessionRosterPortProvider);
        var open = 0;
        for (final s in classes) {
          final places = (await roster.roster(demoStudioSpaceId, s.id)).places;
          expect(places, hasLength(s.taken), reason: s.id);
          expect(s.taken, lessThanOrEqualTo(s.capacity));
          expect(stay, containsAll([for (final p in places) p.memberId]));
          for (final p in places) {
            expect((p.payment!.openMinor == null) != (p.payment!.paidBy == null), isTrue, reason: p.person);
            if (p.payment!.openMinor != null) open++;
          }
        }
        expect(open, greaterThan(0), reason: 'the desk has something to settle');
        expect(classes.where((s) => s.placesLeft == 0 && s.waiting > 0), isNotEmpty);
        final last = facts.count(from: DateTime(kTestNow.year, kTestNow.month, kTestNow.day - 28));
        final before = last.taken / last.offered;
        final ahead = classes.fold(0, (n, s) => n + s.taken) / classes.fold(0, (n, s) => n + s.capacity);
        expect(ahead, closeTo(before, 0.2));
      });

      test('has the place of Ellie Hughes alone in the class on request', () async {
        final asked = demoInversionsNext(facts.today).sessionId;
        final places = (await studio.read(sessionRosterPortProvider).roster(demoStudioSpaceId, asked)).places;
        expect([for (final p in places) p.person], ['Ellie Hughes']);
      });

      test('a class cancelled in time comes back to its pass, one cancelled late does not', () async {
        final book = studio.read(sessionBookingPortProvider);
        final holdings = studio.read(sessionHoldingsPortProvider);
        Future<int?> left(DemoStudioSale sale) async => (await holdings.holdingsOf(demoStudioSpaceId, sale.customerId))
            .entitlements.singleWhere((e) => e.id == 'demo-held-${sale.id}').sessionsLeft;
        final hours = <DemoStudioComing, bool>{};
        for (final c in facts.coming) {
          if (c.paidBy == null) continue;
          final own = await book.bookingsOf(demoStudioSpaceId, c.customerId);
          hours[c] = own.singleWhere((b) => b.id == '${c.held.id}-${c.customerId}').lateAt(now);
        }
        for (final late in [false, true]) {
          final c = hours.entries.where((e) => e.value == late).firstOrNull?.key;
          if (c == null) {
            expect(late, isTrue, reason: 'only the last day before the class may have none');
            continue;
          }
          final before = (await left(c.paidBy!))!;
          await book.cancel(demoStudioSpaceId, requestId: 'c$late', bookingId: '${c.held.id}-${c.customerId}');
          expect(await left(c.paidBy!), late ? before : before + 1);
        }
      });

      test('a place given back goes to who waits, who has it paid by what they hold', () async {
        final book = studio.read(sessionBookingPortProvider);
        final first = facts.coming.firstWhere((c) => c.waiting == 1);
        final gone = facts.coming.firstWhere((c) => c.held.id == first.held.id && c.waiting == null);
        await book.cancel(demoStudioSpaceId, requestId: 'w', bookingId: '${gone.held.id}-${gone.customerId}');
        final places = (await studio.read(sessionRosterPortProvider).roster(demoStudioSpaceId, first.held.id)).places;
        expect(places, hasLength(first.held.places));
        final theirs = places.singleWhere((p) => p.memberId == first.customerId);
        expect(theirs.payment!.openMinor != null || theirs.payment!.paidBy != null, isTrue);
        expect([for (final p in places) p.memberId], isNot(contains(gone.customerId)));
      });

      test('who lets a place on the waiting list go is asked for nothing, and the class stays full', () async {
        final book = studio.read(sessionBookingPortProvider);
        final first = facts.coming.firstWhere((c) => c.waiting == 1);
        Future<BookableSession> read() async => (await book.upcoming(demoStudioSpaceId, from: now,
            to: now.add(const Duration(days: 14)))).singleWhere((s) => s.id == first.held.id);
        final before = await read();
        final answer = await book.cancel(demoStudioSpaceId, requestId: 'l',
            bookingId: '${first.held.id}-${first.customerId}');
        expect(answer.state, SessionBookingState.cancelled);
        final after = await read();
        expect((after.taken, after.waiting), (before.taken, before.waiting - 1));
        final places = (await studio.read(sessionRosterPortProvider).roster(demoStudioSpaceId, first.held.id)).places;
        expect([for (final p in places) p.memberId], isNot(contains(first.customerId)));
      });
    });

    test('its calendar shows the closed days of the facts, and no class is on one', () async {
      final days = demoStudioClosedDays(facts.today);
      expect({for (final c in await studio.read(closureDaysProvider.future)) c.day}, {for (final d in days) d.day});
      expect(days.where((d) => d.day.isBefore(facts.today)), isNotEmpty);
      expect(days.where((d) => d.day.isAfter(facts.today)), isNotEmpty);
      final held = {for (final c in facts.classes) c.day, for (final c in facts.coming) c.held.day};
      expect(held.intersection({for (final d in days) d.day}), isEmpty);
    });

    test('the planner says how many places are taken', () async {
      final plan = await studio.read(sessionPlanReaderProvider).sessions(demoStudioSpaceId, from: now,
          to: now.add(const Duration(days: 13)));
      final taken = <String, int>{};
      for (final c in facts.coming) {
        if (c.waiting == null) taken[c.held.id] = (taken[c.held.id] ?? 0) + 1;
      }
      expect(plan.map((s) => s.id).where(taken.containsKey), isNotEmpty);
      for (final s in plan) {
        if (taken[s.id] case final n?) expect(s.booked, n, reason: s.id);
      }
      expect(taken.values.any((n) => n > 1), isTrue);
    });

    test('the last hour to cancel follows a class that was moved', () async {
      final book = studio.read(sessionBookingPortProvider);
      final c = facts.coming.firstWhere((c) => c.waiting == null && c.held.day.difference(facts.today).inDays > 2 &&
          c.held.day.weekday != DateTime.friday);
      Future<DateTime?> deadline() async => (await book.bookingsOf(demoStudioSpaceId, c.customerId))
          .singleWhere((b) => b.id == '${c.held.id}-${c.customerId}').cancelDeadline;
      final before = await deadline();
      final timetable = demoClassesOf(fixture.space(DemoSpaceKey.studio).money).timetable;
      final entry = (await timetable.entries(demoStudioSpaceId)).singleWhere((e) => e.id == c.held.entryId);
      await timetable.saveDate(demoStudioSpaceId, entry.id, expectedRevision: entry.revision,
          recurrenceDate: c.held.day, change: DateMoved(date: c.held.day, startMinute: c.held.startMinute + 60));
      expect(await deadline(), before!.add(const Duration(hours: 1)));
    });
  });
}
