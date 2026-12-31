// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Invoiced" is one amount in every business of the Demo: the overview and the
// business analysis (the finance figures), the workspace status, page Invoices
// and the register opened from the figure say the same for the same month, less
// the credit notes of that month.
import 'package:deskilo/core/demo/data/customer_kpi_repository.dart';
import 'package:deskilo/core/demo/data/finance_kpi_repository.dart';
import 'package:deskilo/core/demo/data/workspace_status_computation.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/application/receivables_answers.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/register_period.dart';
import 'package:deskilo/features/money/presentation/invoicing/receivables_adapter.dart';
import 'package:flutter_test/flutter_test.dart';

/// The day the visitor opens the Demo, at 10:00.
final _now = DateTime(2026, 5, 13, 10);

/// The months the test reads: the one of the visit and the three before it.
const _months = ['2026-02', '2026-03', '2026-04', '2026-05'];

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

  /// What each place says was invoiced in [month] less its credit notes, by its name.
  Future<Map<String, int?>> placesOf(DemoSpaceKey key, String month) async {
    final space = open(key);
    final money = space.money;
    final finance = await DemoFinanceKpiRepository(
      money: money,
      workspaces: space.workspaces,
      now: _now,
    ).summary(key.id, fromMonth: month, toMonth: month);
    final status = demoWorkspaceStatus(money, month, month);
    final receivables = ReceivablesReader(
      matches: const {},
      reminders: const {},
      rules: DunningRules.defaults,
      now: _now,
      dayOf: (at) => DateTime(at.year, at.month, at.day),
    ).read(money.invoices);
    final [year, number] = [for (final part in month.split('-')) int.parse(part)];
    final page = monthOf(receivables, DateTime(year, number, 15), received: const []).invoiced.byCurrency;
    expect(page.keys.where((c) => c != key.currency), isEmpty, reason: '${key.label} invoices in one currency');
    final register = RegisterPeriod.parse(month, month)!.listed(money.invoices);
    return {
      'finance': finance.invoicedMinor! - finance.creditNotesMinor!,
      'status': status.invoicedCents - status.creditNotesCents,
      'members of the status': status.members.fold<int>(0, (sum, m) => sum + m.invoicedCents),
      'page Invoices': page[key.currency] ?? 0,
      'register': register.fold<int>(0, (sum, i) => sum + i.totalCents),
    };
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
        final listed = RegisterPeriod.parse(month, month)!.listed(money.invoices);
        // a business without VAT states no amount before it: these documents are counted, not guessed
        final known = [for (final i in listed) if (i.vatTotals.isNotEmpty) i];
        expect(customers.netUnknown, listed.length - known.length, reason: '${key.label}, $month');
        expect(
          customers.netMinor,
          known.fold<int>(0, (sum, i) => sum + i.netCents),
          reason: '${key.label}, $month',
        );
      }
    });
  }

  test('invoices without a billing month are in the figure of the month they were issued', () async {
    final said = {
      for (final key in [DemoSpaceKey.home, DemoSpaceKey.studio, DemoSpaceKey.freelancer])
        key: (await placesOf(key, '2026-05'))['finance'],
    };
    expect(said, {
      // one invoice of an order, 950.00
      DemoSpaceKey.home: 95000,
      // 494.00 of its customers and 114.00 for the room Emil Brandt hires
      DemoSpaceKey.studio: 49400 + 11400,
      // three invoices: 108.00, 1,800.00 and 15.00
      DemoSpaceKey.freelancer: 192300,
    });
  });
}
