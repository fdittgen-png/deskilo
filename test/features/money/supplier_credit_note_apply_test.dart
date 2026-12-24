// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The whole way of a supplier's credit note on the Demo: from the held bill to a bill that owes 695.84, with the refusals and
// the answers that got lost on the way.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/realtime/invalidation_registry.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_receipt_actions.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:deskilo/features/money/providers/realtime_invalidations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'purchase_bill_form_kit.dart';
import 'supplier_credit_note_demo.dart';
import 'supplier_credit_note_kit.dart';

const _fromBill = 'purchase-claim-credit-demo-payable-bill-1';

/// What is read again after a save, as the app wires it.
final _registry = invalidationLookupProvider.overrideWithValue(
  (table, {scopes}) => InvalidationRegistry(moneyInvalidations).lookup(table),
);

/// Shows the page of the bill 'bill-1' of [repo] to a person who records and decides purchases.
Future<void> _pump(WidgetTester tester, FakePurchaseRepository repo, {Size size = const Size(1440, 900)}) => pumpBill(
  tester,
  const PurchaseRecord(workspaceId: 'ws', purchaseId: 'bill-1', held: {'managePurchases', 'approveExpenses'}),
  purchases: repo,
  orders: noteOrders(),
  size: size,
  overrides: [_registry],
);

/// Opens the form from the bill and types the number of the paper.
Future<void> _fill(WidgetTester tester) async {
  await tapBill(tester, _fromBill);
  await typeBill(tester, 'credit-note-number', 'AV-77');
}

/// The credit notes [repo] holds.
Future<List<PurchaseSummary>> _notes(FakePurchaseRepository repo) async =>
    [for (final p in await repo.fetchPurchases('ws')) if (p.kind == PurchaseKind.creditNote) p];

/// The payable of the bill in [repo].
Future<PurchaseObligation> _owed(FakePurchaseRepository repo) async => (await repo.fetchDetail('ws', 'bill-1')).obligations.single;

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} px five bags are taken back, and the bill owes 695.84 without a hold', (tester) async {
      final repo = await demoWithHeldBill();
      await _pump(tester, repo, size: size);
      expect((await _owed(repo)).state, ObligationState.held);
      await _fill(tester);
      await tapBill(tester, 'credit-note-apply');
      expect(((await _owed(repo)).state, (await _owed(repo)).remainingCents), (ObligationState.open, 69584));
      // the page of the note names the bill, whose page lists the note
      expect(find.text('Corrects bill F-bill-1'), findsOneWidget);
      await tapBill(tester, 'credit-note-corrected-bill');
      expect(find.textContaining('97.59 · Applied'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('who may not apply it reads who can, and the bill says the draft is not applied yet', (tester) async {
    final repo = await demoWithHeldBill(second: true);
    await _pump(tester, repo);
    await _fill(tester);
    expect(billField('credit-note-apply'), findsNothing);
    expect(find.text('It is saved as a draft. Bea can apply it.'), findsOneWidget);
    await tapBill(tester, 'credit-note-save');
    // the page of the note asks for no approval: a note is applied, and its page says who can
    expect(find.text('A draft: send it for approval when it is complete.'), findsNothing);
    await tapBill(tester, 'credit-note-corrected-bill');
    expect(find.textContaining('97.59 · Not applied yet'), findsWidgets);
    expect((await _owed(repo)).state, ObligationState.held);
  });

  testWidgets('saved but refused, the page of the draft says why', (tester) async {
    final repo = _Unsteady.over(await demoWithHeldBill())..refuse = true;
    await _pump(tester, repo);
    await _fill(tester);
    await tapBill(tester, 'credit-note-apply');
    expect(billField('purchase-notice'), findsOneWidget);
    expect(find.text('Corrects bill F-bill-1'), findsOneWidget);
    expect((await _notes(repo)).single.state, PurchaseState.draft);
  });

  testWidgets('after a lost answer the entries are locked, and the retry records and applies nothing twice', (tester) async {
    final repo = _Unsteady.over(await demoWithHeldBill())..loseAnswer = true;
    await _pump(tester, repo);
    await _fill(tester);
    await tapBill(tester, 'credit-note-apply');
    expect(billField('credit-note-apply'), findsOneWidget);
    await tester.tap(billField('credit-note-number'), warnIfMissed: false);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
    await tapBill(tester, 'credit-note-apply');
    expect(repo.applied.toSet(), hasLength(1));
    expect(repo.applied, hasLength(2));
    expect(((await _notes(repo)).length, (await _owed(repo)).remainingCents), (1, 69584));
  });

  testWidgets('the order leads to the draft that already takes back all rejected goods', (tester) async {
    final repo = await demoWithHeldBill(second: true);
    await pumpBill(
      tester,
      SingleChildScrollView(child: PurchaseOrderReceiptActions(order: noteOrder, workspaceId: 'ws', canWrite: true)),
      purchases: repo,
      orders: noteOrders(),
      overrides: [_registry],
    );
    await tapBill(tester, 'purchase-order-credit-PO-2026-0002');
    await typeBill(tester, 'credit-note-number', 'AV-77');
    await tapBill(tester, 'credit-note-save');
    Navigator.of(tester.element(billField('credit-note-corrected-bill'))).pop();
    await tester.pumpAndSettle();
    expect(billField('purchase-order-credit-PO-2026-0002'), findsNothing);
    await tapBill(tester, 'purchase-order-credit-draft-PO-2026-0002');
    expect(find.text('Corrects bill F-bill-1'), findsOneWidget);
  });
}

/// The Demo behind a connection that refuses or loses the first answer to an application.
class _Unsteady extends FakePurchaseRepository {
  _Unsteady.over(FakePurchaseRepository of) : super(actor: of.actor) {
    varianceTolerancePercent = of.varianceTolerancePercent;
    orderOfBill = of.orderOfBill;
    decisionFacts = of.decisionFacts;
    held.addAll(of.held);
    payables.addAll(of.payables);
  }

  bool refuse = false;
  bool loseAnswer = false;

  /// The request ids an application was sent under.
  final applied = <String>[];

  @override
  Future<PurchaseState> applyCreditNote(String workspaceId, String purchaseId, int revision, String requestId) async {
    applied.add(requestId);
    if (refuse) throw const PostgrestException(message: 'the bill must be approved first', code: DkCode.dkd01);
    final state = await super.applyCreditNote(workspaceId, purchaseId, revision, requestId);
    if (!loseAnswer) return state;
    loseAnswer = false;
    throw TimeoutException('no answer');
  }
}
