// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Invoiced" is one amount in every business of the Demo: the overview and the
// business analysis (the finance figures), the workspace status, page Invoices
// and the register opened from the figure say the same for the same month, the
// credit notes of that month taken off. Each amount is read as its page shows it.
import 'package:deskilo/core/demo/data/asset_valuation_repository.dart';
import 'package:deskilo/core/demo/data/customer_kpi_repository.dart';
import 'package:deskilo/core/demo/data/demo_cost_kpi_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/finance_kpi_repository.dart';
import 'package:deskilo/core/demo/data/lease_commitment_repository.dart';
import 'package:deskilo/core/demo/data/premises_lease_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/room_rental_repository.dart';
import 'package:deskilo/core/demo/data/sales_kpi_repository.dart';
import 'package:deskilo/core/demo/data/workspace_asset_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/data/workspace_status_computation.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/time/business_day.dart';
import 'package:deskilo/features/money/application/receivables_answers.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/register_period.dart';
import 'package:deskilo/features/money/presentation/invoicing/receivables_adapter.dart';
import 'package:deskilo/features/workspace/domain/bi_result.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart' show FinanceSameDaysKpi;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// The day the visitor opens the Demo, at 10:00.
final _now = DateTime(2026, 5, 13, 10);

/// The months the test reads: the one of the visit and the three before it.
const _months = ['2026-02', '2026-03', '2026-04', '2026-05'];

/// What each place says the business [id] invoiced in [month], by the name of the place.
Future<Map<String, int?>> _placesOf(
  DemoMoney money,
  FakeWorkspaceRepository workspaces,
  String id,
  String currency,
  String month, {
  required DateTime now,
}) async {
  final finance = await DemoFinanceKpiRepository(
    money: money,
    workspaces: workspaces,
    now: now,
  ).summary(id, fromMonth: month, toMonth: month);
  final status = demoWorkspaceStatus(money, month, month);
  final receivables = ReceivablesReader(
    matches: const {},
    reminders: const {},
    rules: DunningRules.defaults,
    now: now,
    dayOf: (at) => DateTime(at.year, at.month, at.day),
  ).read(money.invoices);
  final [year, number] = [for (final part in month.split('-')) int.parse(part)];
  final page = monthOf(receivables, DateTime(year, number, 15)).invoiced.byCurrency;
  expect(page.keys.where((c) => c != currency), isEmpty, reason: '$id invoices in one currency');
  return {
    'the card of the overview and the analysis': biFinanceMeasure(finance, 'finance.invoiced').numerator.toInt(),
    'the status': status.invoicedLessCreditsCents,
    'the kinds of the status': status.byKind.values.fold<int>(0, (sum, v) => sum + v),
    'the members of the status': status.members.fold<int>(0, (sum, m) => sum + m.invoicedCents),
    'page Invoices': page[currency] ?? 0,
    'the register': _registerOf(money, month).fold<int>(0, (sum, i) => sum + i.totalCents),
  };
}

/// The documents the register lists when it is opened from the figure of [month].
List<Invoice> _registerOf(DemoMoney money, String month) => RegisterPeriod.parse(month, month)!.listed(money.invoices);

/// What the result says the business [id] sold in [month], before VAT: there is no purchase and no till in it.
Future<int?> _costsOf(DemoMoney money, String id, String currency, String month) async => (await DemoCostKpiRepository(
  sources: (
    purchases: FakePurchaseRepository(),
    invoices: () => money.invoices,
    till: () => null,
    assets: FakeWorkspaceAssetRepository(),
    valuations: FakeAssetValuationRepository(),
    commitments: FakeLeaseCommitmentRepository(),
    leases: FakePremisesLeaseRepository(),
    rooms: FakeRoomRentalRepository(),
  ),
  currencyOf: (_) => currency,
  features: () => const {},
  now: _now,
).summary(id, fromMonth: month, toMonth: month)).netSalesMinor;

/// A document [id] of 2026 without VAT, issued at [issued] in a business in New York.
Invoice _document(String id, int cents, DateTime issued, {String? period, String? creditOf}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'F-$id',
  issuedAt: onBusinessClock(issued, 'America/New_York'),
  period: period,
  title: id,
  lines: [InvoiceLine(kind: 'service', label: id, amountCents: cents, netCents: cents)],
  totalCents: cents,
  vatTotals: [InvoiceVatTotal(percent: 0, category: 'Z', grossCents: cents, netCents: cents, vatCents: 0)],
  currency: 'EUR',
  memberName: 'Ana Martin',
  memberAddress: '',
  workspaceName: 'Test Space',
  workspaceAddress: '',
  issuerName: 'Flo',
  signature: 'f' * 64,
  creditOfInvoiceId: creditOf,
);

void main() {
  late DemoFixture fixture;
  setUp(() => fixture = DemoFixture.build(now: _now));

  /// Opens the business [key] as somebody who belongs to it: some are listed only for their owner or after their link.
  DemoSpaceParts open(DemoSpaceKey key) {
    fixture
      ..revealHouse()
      ..revealStudio()
      ..revealPilates();
    for (final persona in DemoPersona.values) {
      fixture.becomePersona(persona);
      final space = fixture.space(key);
      if (space.workspaces.workspaces.any((w) => w.id == key.id)) return space;
    }
    throw StateError('nobody of the Demo belongs to ${key.label}');
  }

  Future<Map<String, int?>> placesOf(DemoSpaceKey key, String month) {
    final space = open(key);
    return _placesOf(space.money, space.workspaces, key.id, key.currency, month, now: _now);
  }

  for (final key in DemoSpaceKey.values) {
    test('${key.label}: every place says the same amount for a month', () async {
      for (final month in _months) {
        final places = await placesOf(key, month);
        expect(places.values.toSet(), hasLength(1), reason: '${key.label}, $month: $places');
      }
    });

    test('${key.label}: the customers bring together what the documents come to before VAT', () async {
      final money = fixture.space(key).money;
      for (final month in _months) {
        final customers = await DemoCustomerKpiRepository(
          money: money,
          now: _now,
          currency: key.currency,
          namesVisible: () => true,
          dunningEnabled: () => true,
        ).quality(key.id, fromMonth: month, toMonth: month);
        final listed = _registerOf(money, month);
        // a business without VAT states no amount before it: these documents are counted, not guessed
        final known = [for (final i in listed) if (i.vatTotals.isNotEmpty) i];
        expect(customers.netUnknown, listed.length - known.length, reason: '${key.label}, $month');
        expect(
          customers.netMinor,
          known.fold<int>(0, (sum, i) => sum + i.netCents),
          reason: '${key.label}, $month',
        );
        expect(
          await _costsOf(money, key.id, key.currency, month),
          listed.fold<int>(0, (sum, i) => sum + i.netCents),
          reason: '${key.label}, $month: the sales of the result',
        );
      }
    });
  }

  test('invoices without a billing month are in the figure of the month they were issued', () async {
    final said = {
      for (final key in [DemoSpaceKey.home, DemoSpaceKey.studio, DemoSpaceKey.freelancer])
        key: (await placesOf(key, '2026-05'))['the card of the overview and the analysis'],
    };
    expect(said, {
      // one invoice of an order, 950.00; 1,121.04 and 230.40 of Atelier Lumi; 228.00; and 16.20 with 6.48 credited
      DemoSpaceKey.home: 95000 + 112104 + 23040 + 22800 + 1620 - 648,
      // 494.00 of its customers and 114.00 for the room Emil Brandt hires
      DemoSpaceKey.studio: 49400 + 11400,
      // three invoices: 108.00, 1,800.00 and 15.00
      DemoSpaceKey.freelancer: 192300,
    });
  });

  // The documents and the answers of supabase/tests/database/1584_the_same_days.sql, which the server gives.
  test('until the day that is now: the same days of an earlier month, as the server says them', () async {
    final money = DemoMoney()
      ..invoices.addAll([
        _document('a', 10000, DateTime.utc(2026, 2, 2, 15)),
        _document('b', 20000, DateTime.utc(2026, 2, 10, 15)),
        _document('c', 4000, DateTime.utc(2026, 3, 1, 15), period: '2026-02'),
        _document('d', 6000, DateTime.utc(2026, 2, 28, 4, 30)),
        _document('e', 5000, DateTime.utc(2026, 2, 28, 16)),
        _document('credit', -2000, DateTime.utc(2026, 2, 12, 15), creditOf: 'b'),
        _document('year', 50000, DateTime.utc(2025, 3, 15, 15)),
        _document('october', 3000, DateTime.utc(2025, 10, 1, 15)),
        _document('december', 7000, DateTime.utc(2025, 12, 31, 16)),
      ]);
    for (final (invoice, cents, at) in [('a', 10000, DateTime(2026, 2, 3, 10)), ('b', 3000, DateTime(2026, 2, 28, 12))]) {
      money.invoiceMatchesStore[invoice] = InvoiceMatch(
        invoiceId: invoice,
        paidCents: cents,
        resolution: 'exact',
        paymentLedgerId: 'p-$invoice',
        matchedAt: at,
      );
    }
    final finance = DemoFinanceKpiRepository(
      money: money,
      workspaces: FakeWorkspaceRepository.withWorkspace(),
      now: DateTime(2026, 3, 31, 10),
    );
    Future<FinanceSameDaysKpi?> days(String from, [String? to]) async =>
        (await finance.summary('ws-1', fromMonth: from, toMonth: to ?? from)).sameDays;
    expect(await days('2026-02'), (
      invoicedMinor: 36000,
      creditNotesMinor: 2000,
      collectedMinor: 10000,
      fewDaysInvoicedMinor: 36000,
      fewDaysCollectedMinor: 13000,
    ));
    expect((await days('2025-03'))?.invoicedMinor, 50000);
    expect((await days('2025-10', '2025-12'))?.invoicedMinor, 3000);
    for (final (from, to) in [('2026-03', '2026-03'), ('2026-02', '2026-03'), ('2026-01', '2026-01'), ('2025-04', '2025-04')]) {
      expect(await days(from, to), isNull, reason: '$from to $to');
    }
  });

  test('a business that invoices once a month is not said to have fallen by the 13th', () async {
    final notCompared = <String>{};
    for (final key in DemoSpaceKey.values) {
      final space = open(key);
      final april = await DemoFinanceKpiRepository(
        money: space.money,
        workspaces: space.workspaces,
        now: _now,
      ).summary(key.id, fromMonth: '2026-04', toMonth: '2026-04');
      final days = biFinanceSameDays(april, 'finance.invoiced')!;
      if (days.onFewDays) notCompared.add(key.label);
    }
    // its 11,583.80 of April were invoiced at the end of the month
    expect(notCompared, contains(DemoSpaceKey.practice.label));
    // this one invoices all through the month: 132.00 by the 13th of April
    expect(notCompared, isNot(contains(DemoSpaceKey.studio.label)));
  });

  group('two months beside each other, a document of each kind', () {
    final workspaces = FakeWorkspaceRepository.withWorkspace();
    final now = DateTime(2026, 3, 13, 10);
    late DemoMoney money;
    setUp(() {
      money = DemoMoney()
        ..invoices.addAll([
          // the membership of January, billed on the first of February
          _document('membership', 10000, DateTime.utc(2026, 2, 1, 15), period: '2026-01'),
          // a room on the evening of 31 January, which is February in UTC, and what was credited of it two days later
          _document('room', 3000, DateTime.utc(2026, 2, 1, 4, 30)),
          _document('credit', -1000, DateTime.utc(2026, 2, 2, 15), creditOf: 'room'),
        ])
        ..invoiceMatchesStore['room'] = InvoiceMatch(
          invoiceId: 'room',
          paidCents: 3000,
          resolution: 'exact',
          paymentLedgerId: 'p-room',
          matchedAt: DateTime(2026, 2, 5, 12),
        );
    });

    test('each amount stands in its month, on every page', () async {
      for (final (month, minor) in [('2026-01', 13000), ('2026-02', -1000), ('2026-03', 0)]) {
        final places = await _placesOf(money, workspaces, 'ws-1', 'EUR', month, now: now);
        expect(places.values.toSet(), {minor}, reason: '$month: $places');
        expect(await _costsOf(money, 'ws-1', 'EUR', month), minor, reason: '$month: the result');
        final sales = await DemoSalesKpiRepository(
          invoices: () => money.invoices,
          rooms: FakeRoomRentalRepository(),
          bookings: () => const [],
          roomsEnabled: () => false,
          now: now,
        ).quality('ws-1', fromMonth: month, toMonth: month);
        expect(sales.grossMinor, minor, reason: '$month: the sales');
      }
    });

    test('the same documents stand behind it: an equal sum of two others does not pass', () {
      expect([for (final i in _registerOf(money, '2026-01')) (i.id, i.totalCents)], [('membership', 10000), ('room', 3000)]);
      expect([for (final i in _registerOf(money, '2026-02')) (i.id, i.totalCents)], [('credit', -1000)]);
      expect(_registerOf(money, '2026-03'), isEmpty);
    });

    test('the two months together are the sum of the two, and the money came in when it was matched', () async {
      final repository = DemoFinanceKpiRepository(money: money, workspaces: workspaces, now: now);
      final both = await repository.summary('ws-1', fromMonth: '2026-01', toMonth: '2026-02');
      final february = await repository.summary('ws-1', fromMonth: '2026-02', toMonth: '2026-02');
      expect(biFinanceMeasure(both, 'finance.invoiced').numerator, 12000);
      expect((both.invoicedMinor, both.creditNotesMinor), (13000, 1000), reason: 'what was credited is named');
      expect((both.collectedMinor, february.collectedMinor), (3000, 3000));
    });
  });
}
