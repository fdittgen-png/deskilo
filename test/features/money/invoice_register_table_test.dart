// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3606 — the invoice register as a records table, its first consumer. The
// download of a selection (a CSV of the register's columns) carries exactly
// the selected invoices: after a filter change (a hidden row leaves the
// selection) and after a reload (a row that is gone is dropped, and the
// table says so before the download). Each amount is in its own currency's
// column, a name that starts with = is not run by a spreadsheet, and the
// footer totals per currency, says what it adds up, never sums two.
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

Finder _tick(String id) =>
    find.descendant(of: _k('records-row-$id'), matching: find.byType(Checkbox));

/// Three invoices for three members; the second in Swiss francs.
Future<DemoMoney> _money() async {
  final money = DemoMoney();
  for (final member in ['member-1', 'member-2', 'member-3']) {
    await money.invoiceCommands.createInvoice(
      workspaceId: 'ws-1',
      memberId: member,
      period: kTestPeriod,
    );
  }
  money.invoices[1] = money.invoices[1].copyWith(currency: 'CHF');
  return money;
}

Future<List<({String name, String body})>> _pump(
  WidgetTester tester,
  DemoMoney money,
) async {
  SharedPreferences.setMockInitialValues({});
  final saved = <({String name, String body})>[];
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money),
        fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
        typedFileSaverProvider.overrideWithValue(({
          required bytes,
          required fileName,
        }) async {
          saved.add((name: fileName, body: utf8.decode(bytes)));
          return SavedFile('Download/$fileName');
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
      .read(routerProvider)
      .go('/invoice-register');
  await tester.pumpAndSettle();
  return saved;
}

/// Downloads the selection; the file's text.
Future<String> _download(
  WidgetTester tester,
  List<({String name, String body})> saved,
) async {
  await tester.tap(_k('records-bulk-download'));
  await tester.pumpAndSettle();
  expect(saved, isNotEmpty, reason: 'the download wrote a file');
  expect(saved.last.name, endsWith('.csv'));
  return saved.last.body;
}

void main() {
  testWidgets('the download carries exactly the selection, after a filter '
      'takes a selected row out of it', (tester) async {
    final money = await _money();
    final saved = await _pump(tester, money);
    final [a, b, c] = money.invoices;
    await tester.tap(_tick(a.id));
    await tester.tap(_tick(b.id));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    // A filter that hides b takes it out of the selection.
    await tester.enterText(_k('records-filter'), a.number);
    await tester.pumpAndSettle();
    final body = await _download(tester, saved);
    expect(body, contains(a.number));
    expect(body, isNot(contains(b.number)));
    expect(body, isNot(contains(c.number)));
    // The header and one line.
    expect(body.trim().split('\r\n'), hasLength(2));
  });

  testWidgets('after a reload without a selected invoice it is dropped, the '
      'table says so, and the export carries the rest', (tester) async {
    final money = await _money();
    final saved = await _pump(tester, money);
    final [a, b, c] = money.invoices;
    await tester.tap(_tick(a.id));
    await tester.tap(_tick(c.id));
    await tester.pumpAndSettle();
    money.invoices.removeWhere((i) => i.id == c.id);
    ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
        .invalidate(invoicesProvider);
    await tester.pumpAndSettle();
    expect(_k('records-dropped'), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);
    final body = await _download(tester, saved);
    expect(body, contains(a.number));
    expect(body, isNot(contains(b.number)));
    expect(body, isNot(contains(c.number)));
  });

  testWidgets('the numbers are sorted as their series counted them: 10000 after 9999', (tester) async {
    final money = await _money();
    for (final (i, number) in ['INV-2026-10000', 'INV-2026-9999', 'INV-2026-10001'].indexed) {
      money.invoices[i] = money.invoices[i].copyWith(number: number);
    }
    await _pump(tester, money);
    await tester.tap(_k('records-sort-number'));
    await tester.pump();
    double rowOf(int i) => tester.getTopLeft(_k('records-row-${money.invoices[i].id}')).dy;
    expect(rowOf(1), lessThan(rowOf(0)), reason: '9999 before 10000');
    expect(rowOf(0), lessThan(rowOf(2)), reason: '10000 before 10001');
  });

  testWidgets('two currencies give two totals, each in its own currency, of '
      'what is shown, then of the selection', (tester) async {
    final money = await _money();
    await _pump(tester, money);
    expect(find.text('Total of the rows shown'), findsOneWidget);
    expect(tester.widget<Text>(_k('records-total-EUR')).data, '€332.00', reason: '2 × 166.00 EUR');
    expect(_k('records-total-CHF'), findsOneWidget);
    final [_, b, _] = money.invoices;
    await tester.tap(_tick(b.id));
    await tester.pumpAndSettle();
    expect(find.text('Total of the selection'), findsOneWidget);
    expect(_k('records-total-EUR'), findsNothing);
    expect(_k('records-total-CHF'), findsOneWidget);
  });

  testWidgets('beside the total stands what remains to pay of the invoices shown, per currency, then of the selection', (
    tester,
  ) async {
    final money = await _money();
    final [a, b, _] = money.invoices;
    money.invoiceMatchesStore[a.id] = InvoiceMatch(
      invoiceId: a.id,
      paidCents: 6600,
      resolution: MatchResolution.underAccepted.wire,
      matchedAt: kTestNow,
    );
    await _pump(tester, money);
    String? sum(String currency) => tester.widget<Text>(_k('records-sum-remaining-$currency')).data;
    expect(sum('EUR'), '€266.00', reason: '100.00 of the first and 166.00 of the third');
    expect(sum('CHF'), 'CHF\u00a0166.00');
    await tester.tap(_tick(b.id));
    await tester.pumpAndSettle();
    expect(_k('records-sum-remaining-EUR'), findsNothing);
    expect(sum('CHF'), 'CHF\u00a0166.00');
  });

  testWidgets('each amount in its own currency\'s column, no total row; a '
      'name that starts with = is not run by a spreadsheet', (tester) async {
    final money = await _money();
    money.invoices[0] = money.invoices[0].copyWith(
      memberName: '=HYPERLINK("x")',
    );
    final saved = await _pump(tester, money);
    await tester.tap(_k('records-select-shown'));
    await tester.pumpAndSettle();
    final body = await _download(tester, saved);
    final lines = body.replaceFirst('\uFEFF', '').trim().split('\r\n');
    expect(
      lines.first,
      '"Date","Number","Member","Period","Amount","Currency","Status"',
    );
    expect(lines, hasLength(4), reason: 'three invoices, no total row');
    expect(body, contains(',166.00,"EUR",'));
    expect(body, contains(',166.00,"CHF",'));
    expect(body, isNot(contains(',=HYPERLINK')));
    expect(body, isNot(contains('"=HYPERLINK')));
  });

  testWidgets('at 390 the register is cards and keeps the phone guards', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final money = await _money();
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(money: money),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
        .read(routerProvider)
        .go('/invoice-register');
    await tester.pumpAndSettle();
    expect(_k('records-card-${money.invoices.first.id}'), findsOneWidget);
    expect(guardProblems(tester, width: 390), isEmpty);
    semantics.dispose();
  });
}
