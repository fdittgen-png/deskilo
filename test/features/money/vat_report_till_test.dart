// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT report holds the till as the return does. The pgTAP file 1547_till_days_of_the_return.sql proves that the days it pins come
// to the return's amounts at each rate; here the list is made of that very answer, beside the invoice of the same month that was
// paid at the till.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/routing/demo_space_till_ports.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/data/supabase_till_vat_days.dart';
import 'package:deskilo/features/money/domain/till_vat_days.dart';
import 'package:deskilo/features/money/domain/vat_report.dart';
import 'package:deskilo/features/money/presentation/vat_report_actions.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart' show tillSalesLeftOutReaderProvider;
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/business_letters.dart' show letterBusiness;
import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';
import 'till_in_returns_fake.dart';

/// The answer of the server the database test pins, between its two marks.
TillVatDays _pinned() {
  final sql = File('supabase/tests/database/1547_till_days_of_the_return.sql').readAsStringSync();
  final marked = sql.split('-- MONTH\n')[1].split('-- END OF MONTH')[0].trim();
  return tillVatDaysOf(jsonDecode(marked.substring(1, marked.length - 1)));
}

/// The invoice of the same month, paid at the till on the day it was made.
final _invoice = Invoice(
  id: 'i1',
  workspaceId: 'ws-1',
  memberId: 'm-1',
  number: 'F-1',
  issuedAt: WorkspaceTime.at(2026, 11, 10, 9).toUtc(),
  period: '2026-11',
  title: 'Desk',
  lines: const [InvoiceLine(label: 'Desk', amountCents: 12000, vatPercent: 20)],
  totalCents: 12000,
  currency: 'EUR',
  memberName: 'M',
  memberAddress: '',
  workspaceName: 'Rennes',
  workspaceAddress: '',
  issuerName: 'M',
  signature: 's',
);

/// The list of November with [till].
VatReport _november(TillVatDays till) => buildVatReport(
  [_invoice],
  start: DateTime(2026, 11),
  end: DateTime(2026, 11, 30),
  zeroCategory: 'E',
  reference: ActiveTaxReference.current,
  dayOf: WorkspaceTime.dateOf,
).withTill(till, zeroCategory: 'E', tillName: (name) => 'Till $name');

void main() {
  test('a month with two rates, a correction, an invoice paid at the till and a day not closed comes to the return', () {
    final report = _november(_pinned());
    expect(
      [for (final p in report.positions) (p.number, p.customer, p.percent, p.netCents, p.vatCents, p.reversesNumber)],
      [
        ('F-1', 'M', 20.0, 10000, 2000, ''),
        ('Z801', 'Till Front', 20.0, 8000, 1600, ''),
        ('Z801', 'Till Front', 10.0, 2000, 200, ''),
        ('Z803', 'Till Hill', 20.0, 1000, 200, ''),
        ('R613', 'Till Front', 20.0, -3000, -600, 'R611'),
        ('R614', 'Till Front', 5.5, 1000, 55, ''),
      ],
    );
    expect(
      [for (final t in report.rateTotals) (t.percent, t.category, t.netCents, t.vatCents, t.documentCount)],
      [(20.0, 'S', 16000, 3200, 4), (10.0, 'S', 2000, 200, 1), (5.5, 'S', 1000, 55, 1)],
    );
    expect(report.documentCount, 5, reason: 'a day of a till is one document, whatever its rates');
  });

  test('the days nobody closed and what the return leaves out are told apart', () {
    final till = _november(_pinned()).till;
    expect([for (final d in till.notClosed) (d.till, d.grossCents)], [('Front', 1055)]);
    expect(till.leftOut, [(currency: 'CHF', sales: 1, salesMinor: 600, corrections: 0, correctionsMinor: 0)]);
    expect([for (final r in till.unsplit) (r.number, r.totalMinor)], [('R617', 840)]);
  });

  /// Presses the button that makes a list with [make] over [till]; answers the texts of the files that were saved.
  Future<List<String>> press(
    WidgetTester tester,
    FakeTill till,
    Future<void> Function(BuildContext context, WidgetRef ref, {required DateTime start, required DateTime end}) make,
  ) async {
    final saved = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(money: DemoMoney(), workspace: FakeWorkspaceRepository.withWorkspace()),
          testSwitchableReadyWorkspaceContext(),
          currentWorkspaceProvider.overrideWith((ref) async => letterBusiness()),
          tillSalesLeftOutReaderProvider.overrideWithValue(till),
          typedFileSaverProvider.overrideWithValue(
            typedSaverOf(({required bytes, required fileName}) async {
              saved.add(utf8.decode(bytes));
              return '/$fileName';
            }),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                key: const ValueKey('go'),
                onPressed: () => make(context, ref, start: DateTime(2026, 11), end: DateTime(2026, 11, 30)),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('go')));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return saved;
  }

  testWidgets('the file a person saves holds the till and names what is not in it', (tester) async {
    final [file] = await press(tester, FakeTill()..byDay.held = _pinned(), saveVatReportCsv);
    expect(file, contains('"Z801";2026-11-14;"Till Front";20;S;80,00;16,00;96,00;EUR;""'));
    expect(file, contains('not closed'));
    expect(file, contains('1 sale at the till'));
    expect(file, contains('R617'));
  });

  for (final (name, make) in [('letter', showVatReport), ('file', saveVatReportCsv)]) {
    testWidgets('no $name is made while the till cannot be read, and the person is told why', (tester) async {
      expect(await press(tester, FakeTill()..byDay.unreadable = true, make), isEmpty);
      expect(find.textContaining('The list was not made'), findsOneWidget);
    });
  }

  test('the file says under its rows what is not in it, and is unchanged without a till', () {
    final report = _november(const TillVatDays());
    final plain = vatReportCsv(report, currency: 'EUR');
    expect(plain.trim().split('\n'), hasLength(2));
    expect(vatReportCsv(report, currency: 'EUR', notes: ['one; two']), '$plain"# one; two"\n');
  });

  test("the Demo's list comes to its return at each rate", () {
    final fixture = DemoFixture.build();
    final money = fixture.space(DemoSpaceKey.home).money;
    DemoTills.on(fixture).join(DemoSpaceKey.home, money);
    final till = money.till()!;
    final from = DateTime(2000), to = DateTime(2100);
    final sold = <double, int>{}, taxed = <double, int>{};
    for (final t in till.taxPoints) {
      sold.update(t.percent, (s) => s + t.grossCents, ifAbsent: () => t.grossCents);
      taxed.update(t.percent, (s) => s + t.vatCents, ifAbsent: () => t.vatCents);
    }
    final listed = <double, int>{}, listedTax = <double, int>{};
    for (final d in till.vatDays(from, to).inReturn) {
      expect(d.number, isNotEmpty);
      for (final r in d.rates) {
        listed.update(r.percent, (s) => s + r.grossCents, ifAbsent: () => r.grossCents);
        listedTax.update(r.percent, (s) => s + r.grossCents - r.netCents, ifAbsent: () => r.grossCents - r.netCents);
      }
    }
    expect(sold, isNotEmpty);
    expect(listed, sold);
    expect(listedTax, taxed);
  });
}
