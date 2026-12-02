// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #837 — a regrouping invoice can be handed over alone, or with the
// invoices it replaced appended behind it: their own pages, after the
// new one and never overlapping it, each stamped as regrouped. The same
// choice governs the on-screen preview, and the archive keeps both
// either way, the sources reachable only from the regrouping invoice.
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/invoice_pdf.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/screens/invoices.dart' show invoicePageMore, openInvoice, pumpInvoices;

/// Two invoices of one member, regrouped into a third.
Future<
    ({
      DemoMoney money,
      String a,
      String b,
      String settlement,
      String plain,
    })>
    _regrouped() async {
  final money = DemoMoney();
  final a = await money.invoiceCommands.createInvoice(
      workspaceId: 'ws-1', memberId: 'member-1', period: '2026-01');
  final b = await money.invoiceCommands.createInvoice(
      workspaceId: 'ws-1', memberId: 'member-1', period: '2026-02');
  final settlement = await money.invoiceCommands.settleInvoices(
      workspaceId: 'ws-1', memberId: 'member-1', invoiceIds: [a, b]);
  // Paid, so it is a CLOSED document: the archive is where a regrouping
  // and the invoices behind it live once the money has moved.
  final total =
      money.invoices.firstWhere((i) => i.id == settlement).totalCents;
  await money.invoiceCommands.matchInvoice(
    invoiceId: settlement,
    paymentLedgerId: money.seedPayment('member-1', total, period: '2026-01'),
    resolution: MatchResolution.exact,
  );
  // An ordinary closed invoice beside it: nothing to attach, nothing to ask.
  final plain = await money.invoiceCommands.createInvoice(
      workspaceId: 'ws-1', memberId: 'member-1', period: '2026-03');
  await money.invoiceCommands.matchInvoice(
    invoiceId: plain,
    paymentLedgerId: money.seedPayment(
        'member-1',
        money.invoices.firstWhere((i) => i.id == plain).totalCents,
        period: '2026-03'),
    resolution: MatchResolution.exact,
  );
  return (money: money, a: a, b: b, settlement: settlement, plain: plain);
}

/// #3587 R1-d — an issuer downloads from the invoice page's More, opened
/// from the home's Paid and closed list.
Future<void> _download(WidgetTester tester, String id) async {
  await openInvoice(tester, id);
  await invoicePageMore(tester, 'invoice-more-download');
}

/// An admin who reads every invoice but does not issue: the archive (with
/// its nested regrouped sources) is theirs.
FakeWorkspaceRepository _reader() {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.myMember =
      workspace.myMember.copyWith(isOwner: false, isAdmin: true);
  return workspace;
}

void main() {
  test('the regrouping invoice names the invoices it replaced, in issue '
      'order, and a plain invoice names none', () async {
    final r = await _regrouped();
    final settlement =
        r.money.invoices.firstWhere((i) => i.id == r.settlement);
    expect(settlement.settles.map((s) => s.invoiceId), [r.a, r.b]);
    expect(r.money.invoices.firstWhere((i) => i.id == r.a).settles, isEmpty);
  });

  testWidgets('downloading a regrouping invoice asks, and the answer '
      'changes the document: attaching it adds pages after the first',
      (tester) async {
    final r = await _regrouped();
    Uint8List? captured;
    await pumpInvoices(
      tester,
      money: r.money,
      saver: ({required bytes, required fileName}) async {
        captured = Uint8List.fromList(bytes);
        return 'Download/$fileName';
      },
    );
    // Alone first.
    await _download(tester, r.settlement);
    expect(find.byKey(const ValueKey('invoice-annex-with')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('invoice-annex-alone')));
    await tester.pumpAndSettle();
    final alone = captured!.length;
    expect(alone, greaterThan(0));

    // Then with the regrouped invoices attached.
    captured = null;
    await _download(tester, r.settlement);
    await tester.tap(find.byKey(const ValueKey('invoice-annex-with')));
    await tester.pumpAndSettle();
    final withAnnexes = captured!.length;

    expect(withAnnexes, greaterThan(alone),
        reason: 'the two regrouped invoices must add pages of their own');
  });

  testWidgets('a plain invoice is never asked the question', (tester) async {
    final r = await _regrouped();
    Uint8List? captured;
    await pumpInvoices(
      tester,
      money: r.money,
      saver: ({required bytes, required fileName}) async {
        captured = Uint8List.fromList(bytes);
        return 'Download/$fileName';
      },
    );
    await _download(tester, r.plain);
    expect(find.byKey(const ValueKey('invoice-annex-with')), findsNothing);
    expect(captured, isNotNull);
  });

  testWidgets('the archive keeps the regrouping invoice AND the invoices '
      'behind it, nested under it', (tester) async {
    final r = await _regrouped();
    await pumpInvoices(tester, money: r.money, workspace: _reader());
    expect(find.byKey(ValueKey('invoice-${r.settlement}')), findsOneWidget);
    // Not as rows of their own...
    expect(find.byKey(ValueKey('invoice-${r.a}')), findsNothing);
    // ...but as documentation under it, with the PDF as the one thing left.
    expect(find.byKey(ValueKey('archive-folded-${r.a}')), findsOneWidget);
    expect(find.byKey(ValueKey('archive-folded-${r.b}')), findsOneWidget);
    expect(
        find.byKey(ValueKey('archive-folded-pdf-${r.a}')), findsOneWidget);
  });

  test('the annex stamp is the regrouping number, and the watermark '
      'helper prefers it over a copy stamp', () {
    const strings = InvoicePdfStrings(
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
      settledIn: 'Regrouped in INV-2026-9999',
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
        invoiceWatermark(strings,
            proforma: false, voided: false, copy: true),
        'REGROUPED IN INV-2026-9999');
  });
}
