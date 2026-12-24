// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier owes pays a later bill of theirs: the page of the bill offers it beside the payment, asks once with the
// amount, and says what the bill and the supplier owe afterwards. On the Demo, whose refusals are the server's.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/realtime/invalidation_registry.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/money_refusal_words.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_credit_use.dart';
import 'package:deskilo/features/money/providers/realtime_invalidations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'purchase_bill_form_kit.dart';
import 'supplier_credit_note_kit.dart';

const _pay = 'purchase-claim-pay-demo-payable-bill-2';
const _use = 'supplier-credit-use-demo-payable-bill-2';

/// What is read again after a save, as the app wires it.
final _registry = invalidationLookupProvider.overrideWithValue(
  (table, {scopes}) => InvalidationRegistry(moneyInvalidations).lookup(table),
);

/// Shows the page of the later bill 'bill-2' of [repo] to a person who holds the rights [held].
Future<void> _pump(
  WidgetTester tester,
  FakePurchaseRepository repo, {
  Size size = const Size(1440, 900),
  Set<String> held = const {'managePurchases', 'recordOutgoingPayments'},
}) => pumpBill(
  tester,
  PurchaseRecord(workspaceId: 'ws', purchaseId: 'bill-2', held: held),
  purchases: repo,
  size: size,
  overrides: [_registry],
);

/// The draft credit note [id] of [gross] for the bill 'bill-1'.
PurchaseDetail _note(String id, int gross) => PurchaseDetail(
  summary: PurchaseSummary.fromRow({
    'id': id, 'kind': 'credit_note', 'state': 'draft', 'currency': 'EUR', 'original_reference': 'AV-$id',
    'original_date': '2026-12-12', 'gross_cents': gross, 'supplier': {'id': 's-1', 'name': 'Agence Numa'}, 'supplier_id': 's-1',
  }),
  revision: 1,
  lines: [PurchaseLine(lineNo: 1, description: 'Coffee beans', grossCents: gross, netCents: gross, taxCents: 0)],
  sources: const [],
  supplierName: 'Agence Numa',
  supplierNumber: '401',
  originalDocumentId: 'bill-1',
);

/// [repo] with 'bill-1' paid in full, then one credit note for each of [credits], the oldest first, so that the supplier
/// owes them; and 'bill-2' of the same supplier, which owes 793.43 less [paid].
Future<T> _owing<T extends FakePurchaseRepository>(T repo, {List<int> credits = const [9759], int paid = 0}) async {
  SettlementAllocation payment(int cents) => SettlementAllocation(
    id: 'paid-$cents', isReversal: false, amountCents: cents, method: 'bank_transfer', reference: '', paidOn: DateTime(2026, 12, 15),
  );
  repo
    ..addApprovedBill(noteBill('bill-1', state: ObligationState.open), 's-1', payments: [payment(79343)])
    ..addApprovedBill(noteBill('bill-2', state: ObligationState.open), 's-1', payments: [if (paid > 0) payment(paid)]);
  for (final (i, cents) in credits.indexed) {
    repo.add(_note('n$i', cents));
    await repo.applyCreditNote('ws', 'n$i', 1, 'apply-$i');
  }
  return repo;
}

/// The payable of 'bill-2' in [repo].
Future<PurchaseObligation> _owed(FakePurchaseRepository repo) async => (await repo.fetchDetail('ws', 'bill-2')).obligations.single;

/// What the state line of the page says.
String _state(WidgetTester tester) =>
    tester.widget<Text>(find.descendant(of: billField('purchase-state'), matching: find.byType(Text)).first).data!;

/// The amount the dialog holds.
String _amount(WidgetTester tester) => tester
    .widget<EditableText>(find.descendant(of: billField('supplier-credit-amount'), matching: find.byType(EditableText)))
    .controller
    .text;

void main() {
  setUpAll(registerMoneyRefusals);

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} px what the supplier owes is offered beside the payment and settles a part', (tester) async {
      final repo = await _owing(FakePurchaseRepository());
      await _pump(tester, repo, size: size);
      expect(find.text('Agence Numa owes you €97.59'), findsOneWidget);
      expect(billField(_pay), findsOneWidget);
      await tapBill(tester, _use);
      expect(_amount(tester), '97.59');
      expect(find.text('From credit note AV-n0'), findsOneWidget);
      expect(find.text('This bill then owes €695.84'), findsOneWidget);
      expect((await _owed(repo)).remainingCents, 79343, reason: 'nothing is settled before the click');
      await tapBill(tester, 'supplier-credit-save');
      expect((await _owed(repo)).remainingCents, 69584);
      expect(find.byType(AlertDialog), findsNothing);
      expect(_state(tester), 'To pay · €695.84 left');
      expect(find.textContaining('€97.59 settled by credit'), findsOneWidget);
      expect(billField(_use), findsNothing, reason: 'the credit is used up');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a smaller bill takes what it owes, and the page says what the supplier still owes', (tester) async {
    final repo = await _owing(FakePurchaseRepository(), paid: 79343 - 4000);
    await _pump(tester, repo);
    await tapBill(tester, _use);
    expect(_amount(tester), '40.00');
    await tapBill(tester, 'supplier-credit-save');
    expect(_state(tester), 'Settled by credit');
    expect(find.textContaining('Agence Numa still owes you €57.59'), findsOneWidget);
    expect(billField(_pay), findsNothing);
    expect((await repo.fetchSupplierCredits('ws')).single.leftCents, 5759);
  });

  testWidgets('of several credits the oldest comes first, one for each click', (tester) async {
    final repo = await _owing(FakePurchaseRepository(), credits: [1500, 2500]);
    await _pump(tester, repo);
    expect(find.text('Agence Numa owes you €15.00'), findsOneWidget);
    await tapBill(tester, _use);
    await tapBill(tester, 'supplier-credit-save');
    expect(find.textContaining('Agence Numa still owes you €25.00'), findsOneWidget);
    expect(find.text('Agence Numa owes you €25.00'), findsOneWidget);
    expect((await _owed(repo)).remainingCents, 79343 - 1500);
  });

  testWidgets('an amount above the credit or of nothing is not sent; a smaller one says what the bill then owes', (tester) async {
    final repo = await _owing(_Unsteady());
    await _pump(tester, repo);
    await tapBill(tester, _use);
    for (final wrong in ['97.60', '0', '']) {
      await typeBill(tester, 'supplier-credit-amount', wrong);
      expect(find.textContaining('This bill then owes'), findsNothing);
      await tapBill(tester, 'supplier-credit-save');
      expect(find.text('Enter an amount above zero, at most €97.59.'), findsOneWidget);
    }
    expect(repo.sent, isEmpty);
    await typeBill(tester, 'supplier-credit-amount', '50');
    expect(find.text('This bill then owes €743.43'), findsOneWidget);
    await tapBill(tester, 'supplier-credit-save');
    expect((await _owed(repo)).remainingCents, 74343);
  });

  testWidgets('left without the click, the dialog settles nothing', (tester) async {
    final repo = await _owing(_Unsteady());
    final credit = (await repo.fetchSupplierCredits('ws')).single;
    final claim = await _owed(repo);
    int? used = -1;
    await pumpBill(
      tester,
      Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () async => used = await showSupplierCreditDialog(context, 'ws', claim, credit),
          child: const Text('open'),
        ),
      ),
      purchases: repo,
    );
    await tapBill(tester, 'open');
    await tapBill(tester, 'supplier-credit-cancel');
    expect(used, isNull);
    expect(repo.sent, isEmpty);
  });

  testWidgets('nothing is offered to who may not pay, for a held bill, or in another currency', (tester) async {
    final repo = await _owing(FakePurchaseRepository());
    await _pump(tester, repo, held: const {'managePurchases'});
    expect(billField(_use), findsNothing);
    final credit = (await repo.fetchSupplierCredits('ws')).single;
    expect(usableSupplierCredits([credit], supplierId: 's-1', currency: 'USD'), isEmpty);
    expect(usableSupplierCredits([credit], supplierId: 's-2', currency: 'EUR'), isEmpty);
    await tester.pumpWidget(const SizedBox());
    await pumpBill(
      tester,
      const PurchaseRecord(workspaceId: 'ws', purchaseId: 'bill-2', held: {'managePurchases', 'recordOutgoingPayments', 'approveExpenses'}),
      purchases: _Held(await repo.fetchSupplierCredits('ws')),
    );
    expect(find.textContaining('On hold'), findsWidgets);
    expect(find.textContaining('owes you'), findsNothing);
  });

  testWidgets('when what suppliers owe cannot be read, the page still offers the payment', (tester) async {
    final repo = await _owing(_Unsteady());
    repo.unreadable = true;
    await _pump(tester, repo);
    expect(billField(_pay), findsOneWidget);
    expect(billField(_use), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an answer that got lost is asked again under the same id and settles once', (tester) async {
    final repo = await _owing(_Unsteady());
    repo.loseAnswer = true;
    await _pump(tester, repo);
    await tapBill(tester, _use);
    await tapBill(tester, 'supplier-credit-save');
    expect(billField('supplier-credit-save'), findsOneWidget, reason: 'the dialog keeps what was typed');
    await tapBill(tester, 'supplier-credit-save');
    expect(repo.sent.map((c) => c.requestId).toSet(), hasLength(1));
    expect(repo.sent, hasLength(2));
    expect((await _owed(repo)).remainingCents, 69584);
  });

  for (final (code, details, words) in const [
    (DkCode.dkx10, '{"hold_reason":"variance"}', 'This bill is held'),
    (DkCode.dkd01, '{"state":"cancelled"}', 'already decided'),
    (DkCode.dk409, '{"revision":9}', 'changed in the meantime'),
    (DkCode.dkg11, '{"field":"amount","reason":"above_credit","left_cents":100}', 'the supplier owes by now'),
    (DkCode.dkg11, '{"field":"amount","reason":"above_remaining","remaining_cents":100}', 'what is left to pay'),
    (DkCode.dkx11, '{"problem":"self","who":["Bea"],"more":0}', 'Bea'),
  ]) {
    testWidgets('a refusal $code $details is said in words and keeps the dialog', (tester) async {
      final repo = await _owing(_Unsteady());
      repo.refusal = PostgrestException(message: 'refused', code: code, details: details);
      await _pump(tester, repo);
      await tapBill(tester, _use);
      await tapBill(tester, 'supplier-credit-save');
      expect(find.textContaining(words), findsOneWidget);
      expect(billField('supplier-credit-save'), findsOneWidget);
      expect((await _owed(repo)).remainingCents, 79343);
    });
  }
}

/// The Demo behind a line that fails when it is told to; it keeps what it was sent.
class _Unsteady extends FakePurchaseRepository {
  final sent = <SupplierCreditCommand>[];

  /// Whether what suppliers owe cannot be read.
  bool unreadable = false;

  /// Whether the next answer is lost after the act was done.
  bool loseAnswer = false;

  /// Thrown by each use instead of the act.
  PostgrestException? refusal;

  @override
  Future<List<SupplierCredit>> fetchSupplierCredits(String workspaceId) async =>
      unreadable ? throw const PostgrestException(message: 'refused', code: DkCode.dkn01) : await super.fetchSupplierCredits(workspaceId);

  @override
  Future<PurchaseObligation> useSupplierCredit(String workspaceId, SupplierCreditCommand command) async {
    sent.add(command);
    if (refusal case final refused?) throw refused;
    final done = await super.useSupplierCredit(workspaceId, command);
    if (loseAnswer) {
      loseAnswer = false;
      throw TimeoutException('the answer got lost');
    }
    return done;
  }
}

/// A business whose bill 'bill-2' is held while its supplier owes [credits].
class _Held extends NotePurchases {
  _Held(this.credits) : super([noteBill('bill-2')]);

  final List<SupplierCredit> credits;

  @override
  Future<List<SupplierCredit>> fetchSupplierCredits(String workspaceId) async => credits;
}
