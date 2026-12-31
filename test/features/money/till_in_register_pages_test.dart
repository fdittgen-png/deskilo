// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The buttons beside a Spanish or an Italian VAT return save the till with the register, say before the file what it does not
// hold, make no file while the till cannot be read, and ask a business that never had a till for nothing. The receipts are the
// answer pinned by the proof of the server function.
import 'dart:convert' show jsonDecode, utf8;
import 'dart:io';

import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/money/data/supabase_till_vat_days.dart';
import 'package:deskilo/features/money/presentation/vat_register_actions.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import 'till_in_returns_fake.dart';

const _till = 'counterReceipts';

/// The receipts of March 2026 as the server answers them.
TillIssued _march() {
  final text = File('supabase/tests/database/1561_receipts_as_issued.sql').readAsStringSync();
  final answer = text.split('-- MONTH\n')[1].split('-- END OF MONTH')[0].trim();
  return tillIssuedOf(jsonDecode(answer.substring(1, answer.length - 1)));
}

/// An invoice of the same month.
final _invoice = Invoice(
  id: 'F-1',
  workspaceId: 'ws-1',
  memberId: 'm-1',
  number: 'F-1',
  title: 'Desk',
  memberName: 'Ana',
  memberAddress: '',
  workspaceName: 'Tienda',
  workspaceAddress: '',
  issuerName: 'Olga',
  signature: 'x',
  currency: 'EUR',
  issuedAt: DateTime(2026, 3, 11, 9),
  lines: const [InvoiceLine(label: 'Desk', amountCents: 12100, vatPercent: 21)],
  vatTotals: const [InvoiceVatTotal(percent: 21, category: 'S', grossCents: 12100, netCents: 10000, vatCents: 2100)],
  totalCents: 12100,
);

void main() {
  late FakeTill till;
  late Map<String, String> saved;
  setUp(() {
    till = FakeTill();
    saved = {};
  });

  /// Lets reads and movements end.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// The buttons for March 2026 of a business in [country]. [selling] is its switch for the till; null where it never had one.
  Future<void> open(WidgetTester tester, String country, {required bool? selling}) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    final row = workspace.workspaces[0];
    workspace.workspaces[0] = row.copyWith(
      countryCode: country,
      vatRegime: 'vat_registered',
      vatId: country == 'ES' ? 'ESB12345678' : 'IT01234567890',
      featureFlags: {...{...row.featureFlags}..remove(_till), 'invoicing': true, 'standaloneInvoicing': true, _till: ?selling},
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(money: DemoMoney()..invoices.add(_invoice), workspace: workspace),
          tillSalesLeftOutReaderProvider.overrideWithValue(till),
          typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
            saved[fileName] = utf8.decode(bytes, allowMalformed: true);
            return SavedFile(fileName);
          }),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: VatCountryRegisters(start: DateTime(2026, 3), end: DateTime(2026, 3, 31), registers: true)),
        ),
      ),
    );
    await settle(tester);
  }

  /// Presses the control [key].
  Future<void> press(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  testWidgets('a Spanish business is told what its message leaves out, and saves it with the till', (tester) async {
    till.byDay.ofReceipts = _march();
    await open(tester, 'ES', selling: true);
    await press(tester, 'vat-register-es-sii');
    expect(saved, isEmpty);
    expect(find.byType(VatRegisterNotInFileDialog), findsOneWidget);
    expect(find.textContaining('1 sale at the till'), findsOneWidget);
    expect(find.textContaining('6.05'), findsOneWidget);
    expect(find.textContaining('B-0012'), findsOneWidget);
    await press(tester, 'vat-register-not-in-file-save');
    expect(saved.values.single, allOf(contains('A2026-0002'), contains('F-1')));
  });

  testWidgets('a person who does not want the file without those sales saves none', (tester) async {
    till.byDay.ofReceipts = _march();
    await open(tester, 'ES', selling: true);
    await press(tester, 'vat-register-es-sii');
    await press(tester, 'vat-register-not-in-file-cancel');
    expect(saved, isEmpty);
  });

  testWidgets('the libro takes the till of the year so far', (tester) async {
    await open(tester, 'ES', selling: true);
    await press(tester, 'vat-register-es-libro');
    await press(tester, 'vat-register-activity-ok');
    expect(saved, hasLength(1));
    expect(till.byDay.asked, [(workspaceId: 'ws-1', from: DateTime(2026), to: DateTime(2026, 3, 31))]);
  });

  for (final (country, button) in [('ES', 'vat-register-es-sii'), ('IT', 'vat-register-it-corrispettivi')]) {
    testWidgets('a till that cannot be read makes no file in $country, and trying again works', (tester) async {
      till.byDay
        ..ofReceipts = TillIssued(entries: _march().entries.where((e) => !e.leftOut).toList())
        ..unreadable = true;
      await open(tester, country, selling: true);
      await press(tester, button);
      expect(saved, isEmpty);
      expect(find.textContaining('The file was not saved: the sales at the till could not be read'), findsOneWidget);
      till.byDay.unreadable = false;
      await press(tester, 'vat-register-till-retry');
      expect(saved.values.single, contains('A2026-0002'));
    });
  }

  testWidgets('a business that never had a till saves its message, and nobody asks for one', (tester) async {
    till.byDay.unreadable = true;
    await open(tester, 'ES', selling: null);
    await press(tester, 'vat-register-es-sii');
    expect(till.byDay.asked, isEmpty);
    expect(saved.values.single, contains('F-1'));
  });

  testWidgets('a till that is switched off still has its earlier sales in the file', (tester) async {
    till.byDay.ofReceipts = TillIssued(entries: _march().entries.where((e) => !e.leftOut).toList());
    await open(tester, 'ES', selling: false);
    await press(tester, 'vat-register-es-sii');
    expect(saved.values.single, contains('A2026-0002'));
  });

  testWidgets('a till that is switched off and cannot be read is named, and the person decides', (tester) async {
    till.byDay.unreadable = true;
    await open(tester, 'ES', selling: false);
    await press(tester, 'vat-register-es-sii');
    expect(saved, isEmpty);
    expect(find.textContaining('The till is switched off'), findsOneWidget);
    await press(tester, 'vat-register-not-in-file-save');
    expect(saved.values.single, contains('F-1'));
  });

  testWidgets('an Italian business saves its takings beside a register without them, and is told what they are', (tester) async {
    till.byDay.ofReceipts = _march();
    await open(tester, 'IT', selling: true);
    expect(find.textContaining('to compare with what the till transmitted'), findsOneWidget);
    await press(tester, 'vat-register-it-corrispettivi');
    await press(tester, 'vat-register-not-in-file-save');
    expect(saved.values.single, allOf(startsWith('data;primo_numero;'), contains('A2026-0002'), isNot(contains('F-1'))));
    saved.clear();
    till.byDay.asked.clear();
    await press(tester, 'vat-register-it-registro');
    expect(saved.values.single, allOf(contains('F-1'), isNot(contains('A2026-0002'))));
    expect(till.byDay.asked, isEmpty);
  });

  testWidgets('an Italian business without takings is offered no file of them', (tester) async {
    await open(tester, 'IT', selling: null);
    expect(find.byKey(const ValueKey('vat-register-it-registro')), findsOneWidget);
    expect(find.byKey(const ValueKey('vat-register-it-corrispettivi')), findsNothing);
  });

  testWidgets('an Italian till that is switched off keeps its file for a period it sold in', (tester) async {
    final button = find.byKey(const ValueKey('vat-register-it-corrispettivi'));
    till.inside.held = const TillInReturns(currency: 'EUR', sales: 2, salesMinor: 1613);
    await open(tester, 'IT', selling: false);
    expect(button, findsOneWidget);
  });

  testWidgets('an Italian till that is switched off and sold nothing is offered no file', (tester) async {
    await open(tester, 'IT', selling: false);
    expect(find.byKey(const ValueKey('vat-register-it-corrispettivi')), findsNothing);
  });

  testWidgets('a till that sold nothing says so instead of saving an empty file', (tester) async {
    await open(tester, 'IT', selling: true);
    await press(tester, 'vat-register-it-corrispettivi');
    expect(find.textContaining('The till sold nothing in this period'), findsOneWidget);
    expect(saved, isEmpty);
  });
}
