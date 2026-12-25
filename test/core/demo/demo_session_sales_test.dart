// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The three amounts of the classes and the rows behind them, in the Demo, by the rules of `kpi_session_sales` and its two
// lists: worked out by hand on a few lines of money.
import 'package:deskilo/core/demo/data/demo_session_kpi.dart';
import 'package:deskilo/core/demo/data/demo_session_sales.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_session_sales.dart';
import 'package:deskilo/features/workspace/domain/kpi_sessions.dart';
import 'package:deskilo/features/workspace/domain/session_kpi_rows.dart';
import 'package:flutter_test/flutter_test.dart';

final _from = DateTime.utc(2026, 7), _to = DateTime.utc(2026, 8), _now = DateTime.utc(2026, 8, 10);

/// A class on [day] of July at 10:00 by [teachers], with [came] customers of its own.
DemoCountedClass _class(int day, {int came = 6, List<String> teachers = const ['ana']}) => DemoCountedClass(
  id: 'class-$day', service: const (id: 'yoga', name: 'Yoga'), room: 'Blue room', startsAt: DateTime.utc(2026, 7, day, 10),
  endsAt: DateTime.utc(2026, 7, day, 11), teachers: [for (final t in teachers) (id: t, name: t)], offered: 12, came: came,
  notCome: 0, attendanceOpen: 0, cancelledLate: 0, waiting: 0, people: {for (var i = 0; i < came; i++) 'p-$day-$i'},
);

/// One line of money of [minor] in the figure [id].
DemoSaleFact _line(String id, int minor, {int day = 5, int? classDay, String currency = 'GBP', String sale = 's',
    SessionSaleKind kind = SessionSaleKind.pass, bool open = false, bool own = false, String? ref}) => (
  metricId: id, ref: ref ?? '$id-$sale-$minor', at: DateTime.utc(2026, 7, day, 10), kind: kind, minor: minor,
  currency: currency, classId: classDay == null ? null : 'class-$classDay', number: null, open: open, sale: sale, own: own,
);

/// [query] on [facts] and [classes] in July.
DemoSalesQuestion _ask(List<DemoSaleFact> facts, List<DemoCountedClass> classes,
        {SessionKpiQuery query = const SessionKpiQuery()}) =>
    DemoSalesQuestion(facts: facts, classes: {for (final c in classes) c.id: c}, from: _from, to: _to, query: query,
        now: _now, timezone: 'UTC');

/// The Demo's source over [facts] for somebody with the rights [finances] and [people].
DemoSessionMoney _source(List<DemoSaleFact> facts, {bool finances = true, bool people = true, List<DemoCountedClass>? classes}) =>
    DemoSessionMoney(classes: () async => classes ?? [_class(5)], facts: (_) => facts, mayFinances: () async => finances,
        mayPeople: () async => people, now: () => _now, timezoneOf: (_) => 'UTC');

void main() {
  test('a pass of ten at 100.00 used four times: 40.00 of worth, 60.00 not used, a membership beside them', () {
    final facts = [
      _line(salesInvoicedKpiId, 10000, own: true),
      _line(salesInvoicedKpiId, 5900, sale: 'm', kind: SessionSaleKind.membership, own: true),
      for (var n = 1; n <= 4; n++) _line(sessionsValueKpiId, 1000, day: n, classDay: n, ref: 'use-$n'),
    ];
    final k = _ask(facts, [for (var n = 1; n <= 4; n++) _class(n)]).answer().currencies.single;
    expect(k.whole, (invoiced: 15900, received: 0, value: 4000));
    expect((k.notUsedMinor, k.notAllocatedMinor), (6000, 5900));
  });

  test('two currencies are two answers, in the order of their names', () {
    final k = _ask([_line(salesInvoicedKpiId, 1000), _line(salesInvoicedKpiId, 700, currency: 'EUR')], const []).answer();
    expect([for (final c in k.currencies) (c.currency, c.whole.invoiced)], [('EUR', 700), ('GBP', 1000)]);
  });

  test('nothing sold is said, and a worth nobody can read leaves the answer partial', () {
    expect(_ask(const [], [_class(5)]).answer().reasons, ['nothing_sold']);
    final open = _ask([_line(sessionsValueKpiId, 0, classDay: 5, open: true)], [_class(5)]).answer();
    expect(open.quality, {KpiQuality.partial});
    expect(open.reasons, ['worth_open']);
  });

  test('by service: what is of no single class stands last, under its own key', () {
    final k = _ask(
      [_line(salesInvoicedKpiId, 10000), _line(salesInvoicedKpiId, 1200, classDay: 5, kind: SessionSaleKind.place)],
      [_class(5)],
      query: const SessionKpiQuery(cut: SessionKpiDimension.service),
    ).answer();
    expect([for (final p in k.currencies.single.parts) (p.key, p.name, p.amounts.invoiced)],
        [('yoga', 'Yoga', 1200), (sessionSalesNotAllocated, '', 10000)]);
  });

  group('teachers', () {
    const cut = SessionKpiQuery(cut: SessionKpiDimension.practitioner);

    test('a class of two stands under both, and the answer says so', () {
      final k = _ask([_line(sessionsValueKpiId, 900, classDay: 5)], [_class(5, teachers: ['ana', 'ben'])], query: cut).answer();
      expect([for (final p in k.currencies.single.parts) (p.key, p.amounts.value)], [('ana', 900), ('ben', 900)]);
      expect(k.partsOverlap, isTrue);
    });

    test('a group too small is withheld in the figure and in its rows', () {
      final small = _ask([_line(sessionsValueKpiId, 900, classDay: 5)], [_class(5, came: 3)], query: cut);
      expect(small.answer().currencies, isEmpty);
      expect(small.answer().reasons, ['group_too_small']);
      final rows = small.saleRows(sessionsValueKpiId, after: 0, people: true);
      expect(rows.withheld, isTrue);
      expect(rows.rows, isEmpty);
    });
  });

  test('the second page of rows begins where the first ended', () async {
    final facts = [for (var n = 0; n < 130; n++) _line(salesReceivedKpiId, 100 + n, ref: 'r-${1000 + n}')];
    final source = _source(facts);
    final first = await source.page('ws', salesReceivedKpiId, from: _from, to: _to);
    final second = await source.page('ws', salesReceivedKpiId, from: _from, to: _to, after: first.next);
    expect((first.rows.length, first.next, second.rows.length, second.next), (100, 100, 30, null));
    expect([...first.rows, ...second.rows].cast<SessionSaleRow>().map((r) => r.amountMinor), [for (var n = 0; n < 130; n++) 100 + n]);
  });

  test('without the finances no amount, without the people no worth of a class and no teacher', () async {
    final facts = [_line(salesInvoicedKpiId, 1200, classDay: 5), _line(sessionsValueKpiId, 1200, classDay: 5)];
    Future<SessionRowsPage> rows(DemoSessionMoney s, String id) => s.page('ws', id, from: _from, to: _to);
    final refused = throwsA(isA<KpiForbidden>());
    final noMoney = _source(facts, finances: false), noPeople = _source(facts, people: false);
    await expectLater(noMoney.sales('ws', from: _from, to: _to, query: const SessionKpiQuery()), refused);
    await expectLater(rows(noMoney, salesInvoicedKpiId), refused);
    await expectLater(rows(noPeople, sessionsValueKpiId), refused);
    await expectLater(noPeople.sales('ws', from: _from, to: _to,
        query: const SessionKpiQuery(cut: SessionKpiDimension.practitioner)), refused);
    // the invoice itself may be read, and names no class; the class is there without who gave it
    expect((await rows(noPeople, salesInvoicedKpiId)).rows.single.sessionId, isNull);
    final held = (await rows(noPeople, fillRateKpiId)).rows.single as SessionHeldRow;
    expect((held.offered, held.teachers.length, held.teachersWithheld), (12, 0, false));
    final named = (await rows(_source(facts), fillRateKpiId)).rows.single as SessionHeldRow;
    expect(named.teachers.single.id, 'ana');
  });
}
