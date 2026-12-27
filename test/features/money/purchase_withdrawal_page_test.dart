// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages of a bill that gave way to the supplier's invoice and of the document that withdraws it, and their rows in the
// list: what they say, where they lead, and that nothing is left to do on them.
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_document_list.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchase_bill_form_kit.dart';
import 'supplier_credit_note_kit.dart';

const _all = {'managePurchases', 'approveExpenses', 'recordOutgoingPayments'};

/// The purchases of a business with the approved bill 'bill-1' and the supplier's invoice RE-7 for it, which another person
/// captured; answers them with the id of the invoice.
Future<(FakePurchaseRepository, String)> _purchases({bool withdrawn = true}) async {
  final repo = FakePurchaseRepository(actor: () => 'me')
    ..clock = (() => DateTime(2026, 12, 23, 10))
    ..addApprovedBill(noteBill('bill-1'), 's-1');
  final invoice = await repo.saveDraft(
    'ws',
    'invoice',
    oneLineBill(grossCents: 79343, supplierId: 's-1', reference: 'RE-7', originalDate: DateTime(2026, 12, 20)),
  );
  repo.billMaker[invoice] = 'bea';
  if (withdrawn) await repo.withdrawBill('ws', 'bill-1', invoiceId: invoice);
  return (repo, invoice);
}

/// Shows the page of [id] to somebody who holds every right on purchases.
Future<void> _open(WidgetTester tester, FakePurchaseRepository repo, String id, {double width = 1440}) => pumpBill(
  tester,
  PurchaseRecord(workspaceId: 'ws', purchaseId: id, held: _all),
  purchases: repo,
  orders: noteOrders(),
  size: Size(width, 900),
  overrides: [purchaseDecisionReadsProvider.overrideWithValue(repo)],
);

/// What the page offers to do with the document: its buttons by their keys.
Set<String> _acts(WidgetTester tester) => {
  for (final w in tester.widgetList(find.byWidgetPredicate((w) => w is ButtonStyleButton || w is IconButton || w is PopupMenuButton)))
    if (w.key case ValueKey<String>(:final value)) value,
};

void main() {
  testWidgets('a bill still owed offers its payment and its order, which the tests below find gone', (tester) async {
    final (repo, _) = await _purchases(withdrawn: false);
    await _open(tester, repo, 'bill-1');
    final acts = _acts(tester).join(' ');
    expect(acts, allOf(contains('purchase-claim-pay'), contains('purchase-match-order')));
    expect(billField('purchase-withdrawn-about'), findsNothing);
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('at ${width.toInt()} px the withdrawn bill says what took its place, and nothing is left to do', (tester) async {
      final (repo, _) = await _purchases();
      await _open(tester, repo, 'bill-1', width: width);
      expect(find.textContaining('Withdrawn: replaced by invoice RE-7'), findsWidgets);
      expect(find.textContaining('Nothing is owed for that bill any more.'), findsOneWidget);
      expect(billField('purchase-withdrawn-invoice'), findsOneWidget);
      expect(billField('purchase-withdrawn-document'), findsOneWidget);
      expect(billField('purchase-withdrawn-bill'), findsNothing);
      expect(_acts(tester), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('at ${width.toInt()} px the withdrawal is no credit note, and leads to the bill and the invoice', (tester) async {
      final (repo, _) = await _purchases();
      final by = (await repo.fetchDetail('ws', 'bill-1')).summary.withdrawal!;
      await _open(tester, repo, by.id, width: width);
      expect(find.textContaining('Withdrawal of a bill'), findsWidgets);
      expect(find.textContaining('redit note'), findsNothing);
      expect(billField('purchase-withdrawn-bill'), findsOneWidget);
      expect(billField('purchase-withdrawn-invoice'), findsOneWidget);
      expect(_acts(tester), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the way to the invoice opens it', (tester) async {
    final (repo, _) = await _purchases();
    await _open(tester, repo, 'bill-1');
    await tapBill(tester, 'purchase-withdrawn-invoice');
    expect(find.textContaining('RE-7'), findsWidgets);
    expect(find.textContaining('Supplier bill RE-7'), findsWidgets);
  });

  testWidgets('the list names the bill as replaced and the withdrawal for what it is', (tester) async {
    final (repo, _) = await _purchases();
    final opened = <String>[];
    await pumpBill(
      tester,
      SingleChildScrollView(
        child: PurchaseDocumentList(workspaceId: 'ws', purchases: await repo.fetchPurchases('ws'), onOpen: opened.add),
      ),
      purchases: repo,
    );
    // the bill and the document that withdraws it both say why nothing is owed
    expect(find.text('Withdrawn: replaced by invoice RE-7'), findsNWidgets(2));
    expect(find.text('Withdrawal of a bill'), findsOneWidget);
    expect(find.textContaining('redit note'), findsNothing);
    await tester.tap(find.textContaining('Withdrawal of a bill'));
    expect(opened, [(await repo.fetchDetail('ws', 'bill-1')).summary.withdrawal!.id]);
  });
}
