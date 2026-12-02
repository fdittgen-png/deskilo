// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #831 — settled sources fold under their settlement: the settlement
// carries the sources' lines tagged with their number; the sources
// leave the open list, the archive and the member's list as peers and
// nest under it with the stamped PDF as their one affordance; the
// detail sheet of a source says so and offers reading only; the
// watermark priority; exports count the originals once.

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accountant_csv.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/invoice_pdf.dart';
import 'package:deskilo/features/money/domain/vat_declaration_build.dart';
import 'package:deskilo/features/money/presentation/invoice_status.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/invoices.dart'
    show openInvoice, openInvoicePageMore, pumpInvoices, showInvoicesByInvoice;
import '../../helpers/test_workspace_context.dart';

/// Two open invoices of member-1 regrouped into one.
Future<({DemoMoney money, String a, String b, String settlement})>
    _settledMoney() async {
  final money = DemoMoney();
  final a = await money.invoiceCommands.createInvoice(
      workspaceId: 'ws-1', memberId: 'member-1', period: '2026-01');
  final b = await money.invoiceCommands.createInvoice(
      workspaceId: 'ws-1', memberId: 'member-1', period: '2026-02');
  final settlement = await money.invoiceCommands.settleInvoices(
    workspaceId: 'ws-1',
    memberId: 'member-1',
    invoiceIds: [a, b],
  );
  return (money: money, a: a, b: b, settlement: settlement);
}

void main() {
  test('the fake settlement carries every source line, tagged with its '
      'number, and points the sources at it', () async {
    final s = await _settledMoney();
    final settlement = s.money.invoices.firstWhere((i) => i.id == s.settlement);
    expect(settlement.kind, InvoiceKind.settlement);
    expect(settlement.lines.every((l) => l.sourceNumber.isNotEmpty), isTrue);
    expect(settlement.lines.map((l) => l.sourceNumber).toSet().length, 2);
    for (final id in [s.a, s.b]) {
      final source = s.money.invoices.firstWhere((i) => i.id == id);
      expect(source.settledByInvoiceId, s.settlement);
      expect(source.isFolded, isTrue);
    }
    expect(settledByNumberOf(
        s.money.invoices.firstWhere((i) => i.id == s.a), s.money.invoices),
        settlement.number);
  });

  test('the watermark: proforma first, then "regrouped in", then voided, '
      'then copy', () {
    InvoicePdfStrings strings({String settledIn = ''}) => InvoicePdfStrings(
          invoiceTitle: '',
          issuedOn: '',
          issuedBy: '',
          billedTo: '',
          total: '',
          signature: '',
          voided: '',
          voidedWatermark: 'Erroneous',
          proforma: 'Proforma',
          copy: 'Copy',
          settledIn: settledIn,
          replaces: '',
          description: '',
          charges: '',
          payments: '',
          annex: '',
          attendance: '',
          activity: '',
          reserved: '',
          page: '',
        );
    expect(
        invoiceWatermark(strings(settledIn: 'Regrouped in X'),
            proforma: false, voided: false, copy: true),
        'REGROUPED IN X');
    expect(
        invoiceWatermark(strings(settledIn: 'Regrouped in X'),
            proforma: true, voided: false, copy: false),
        'PROFORMA');
    expect(invoiceWatermark(strings(), proforma: false, voided: true, copy: true),
        'ERRONEOUS');
    expect(invoiceWatermark(strings(), proforma: false, voided: false, copy: true),
        'COPY');
    expect(invoiceWatermark(strings(), proforma: false, voided: false, copy: false),
        '');
  });

  test('exports count the originals once: the VAT declaration and the '
      'accountant CSV skip the settlement document', () async {
    final s = await _settledMoney();
    final lines = computeVatDeclarationLines(
        s.money.invoices, DateTime(2020), DateTime(2040), dayOf: WorkspaceTime.dateOf, reference: ActiveTaxReference.current);
    final settlement = s.money.invoices.firstWhere((i) => i.id == s.settlement);
    final declared = lines.fold<int>(0, (t, l) => t + l.grossCents);
    final sources = s.money.invoices
        .where((i) => i.kind != InvoiceKind.settlement)
        .fold<int>(0, (t, i) => t + i.chargesCents);
    expect(declared, sources);
    expect(declared, isNot(sources + settlement.chargesCents));
    final csv = buildAccountantCsv(
      invoices: s.money.invoices,
      matches: const {},
      generatedAt: DateTime(2026, 9),
      workspaceName: 'Test Space',
    );
    expect(csv, isNot(contains(settlement.number)));
  });

  testWidgets('the home lists the settlement as open and its sources as '
      'closed, each source reading where it went with its PDF only',
      (tester) async {
    final s = await _settledMoney();
    await pumpInvoices(tester, money: s.money);
    // #3587 — the open invoices, one line per invoice.
    await showInvoicesByInvoice(tester);
    expect(find.byKey(ValueKey('invoicing-row-${s.settlement}')),
        findsOneWidget);
    expect(find.byKey(ValueKey('invoicing-row-${s.a}')), findsNothing);
    expect(find.byKey(ValueKey('invoicing-row-${s.b}')), findsNothing);
    // A source is on the closed list; its page (#3587 R1-d) says where it
    // went and keeps the PDF, never a reminder, a match or a correction.
    await openInvoice(tester, s.a);
    expect(find.textContaining('Regrouped in INV-2026-9999'), findsWidgets);
    expect(find.byKey(const ValueKey('invoice-page-remind')), findsNothing);
    expect(find.byKey(const ValueKey('invoice-page-match')), findsNothing);
    await openInvoicePageMore(tester);
    expect(find.byKey(const ValueKey('invoice-more-download')), findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-more-hold')), findsNothing);
    expect(find.byKey(const ValueKey('invoice-more-replace')), findsNothing);
    expect(find.byKey(const ValueKey('invoice-more-cancel')), findsNothing);
  });

  testWidgets('with the flag off the sources stay peers', (tester) async {
    final s = await _settledMoney();
    await pumpInvoices(
      tester,
      money: s.money,
      workspace: FakeWorkspaceRepository.withWorkspace(
          featureFlags: const {'settlementFold': false}),
    );
    // #3587 — the source stays an open invoice of its own.
    await showInvoicesByInvoice(tester);
    expect(find.byKey(ValueKey('invoicing-row-${s.a}')), findsOneWidget);
  });

  testWidgets('the member sees the settlement with its sources under it, '
      'never the sources as invoices of their own', (tester) async {
    final s = await _settledMoney();
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(), money: s.money),
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My finances'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('money-face-invoices')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(ValueKey('my-invoice-${s.settlement}')), 160, scrollable: find.descendant(of: find.byKey(const ValueKey('money-face-body-invoices')), matching: find.byType(Scrollable)));
    expect(find.byKey(ValueKey('my-invoice-${s.settlement}')), findsOneWidget);
    expect(find.byKey(ValueKey('my-invoice-${s.a}')), findsNothing);
    expect(find.byKey(ValueKey('my-invoice-folded-${s.a}')), findsOneWidget);
    expect(find.byKey(ValueKey('my-invoice-folded-pdf-${s.a}')), findsOneWidget);
  });

  testWidgets('a source\'s detail says where it went and keeps reading and '
      'the PDF only', (tester) async {
    final s = await _settledMoney();
    final source = s.money.invoices.firstWhere((i) => i.id == s.a);
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(), money: s.money),
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => FilledButton(
              key: const ValueKey('open'),
              onPressed: () => showInvoiceDetailSheet(
                context,
                ref: ref,
                view: InvoiceDetailView(
                  invoice: source,
                  match: null,
                  canIssue: true,
                  isEu: true,
                  settledByNumber: 'INV-2026-9999',
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invoice-detail-folded')), findsOneWidget);
    expect(find.textContaining('Regrouped in INV-2026-9999'), findsOneWidget);
    expect(find.byKey(ValueKey('invoice-download-${s.a}')), findsOneWidget);
    expect(find.byKey(ValueKey('invoice-remind-${s.a}')), findsNothing);
    expect(find.byKey(ValueKey('invoice-markpaid-${s.a}')), findsNothing);
    expect(find.byKey(ValueKey('invoice-void-${s.a}')), findsNothing);
  });

  testWidgets('an open sheet shows the e-invoice action once the workspace '
      'context becomes ready, without reopening (#3441)', (tester) async {
    final s = await _settledMoney();
    final invoice = s.money.invoices.firstWhere((i) => i.id == s.settlement);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...standardTestOverrides(
            workspace: FakeWorkspaceRepository.withWorkspace(), money: s.money),
        testSwitchableReadyWorkspaceContext(),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => FilledButton(
              key: const ValueKey('open'),
              onPressed: () => showInvoiceDetailSheet(
                context,
                ref: ref,
                view: InvoiceDetailView(
                  invoice: invoice,
                  match: null,
                  canIssue: true,
                  isEu: false,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const ValueKey('open'))),
    );
    container.read(testContextReady.notifier).set(ready: false);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('invoice-einvoice-action')),
        findsNothing);
    container.read(testContextReady.notifier).set(ready: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('invoice-einvoice-action')),
        findsOneWidget);
  });

  testWidgets('an open sheet follows the workspace context: visible, hidden '
      'while it is unavailable, visible again (the captured flag is true)', (tester) async {
    final s = await _settledMoney();
    final invoice = s.money.invoices.firstWhere((i) => i.id == s.settlement);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...standardTestOverrides(
            workspace: FakeWorkspaceRepository.withWorkspace(), money: s.money),
        testSwitchableReadyWorkspaceContext(),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => FilledButton(
              key: const ValueKey('open'),
              onPressed: () => showInvoiceDetailSheet(
                context,
                ref: ref,
                view: InvoiceDetailView(
                  invoice: invoice,
                  match: null,
                  canIssue: true,
                  isEu: true,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const ValueKey('open'))),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('invoice-einvoice-action')),
        findsOneWidget);
    container.read(testContextReady.notifier).set(ready: false);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('invoice-einvoice-action')),
        findsNothing);
    container.read(testContextReady.notifier).set(ready: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('invoice-einvoice-action')),
        findsOneWidget);
  });

}
