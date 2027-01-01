// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A credit note for the price on the Demo, from the bill that is above its order to the page of the note: it says that no
// goods go back and what became of the value of the stock, and it can be taken back, after which the bill stands as before.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/realtime/invalidation_registry.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/money_refusal_words.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_credit_note_applied.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/realtime_invalidations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'purchase_bill_form_kit.dart';
import 'supplier_credit_note_kit.dart';

/// Five books at 13.00 plus 5.5 %, against an order at 12.00.
const _books = PurchaseLine(
  lineNo: 1, description: 'Book', grossCents: 6858, netCents: 6500, taxCents: 358, taxRatePercent: 5.5, recoverableTaxCents: 358,
  recognitionKind: 'stock', serviceId: 'book', quantity: 5, unit: 'piece');

/// The bill as it stands before anybody pays it: 68.58.
PurchaseDetail _bill() {
  final b = noteBill('bill-1', lines: const [_books]);
  return PurchaseDetail(summary: b.summary, revision: b.revision, lines: b.lines, sources: const [], supplierName: b.supplierName);
}

/// The Demo with the bill held, and what a note did to its goods as [goods] says.
FakePurchaseRepository _demo({CreditedGoods? goods}) => FakePurchaseRepository(actor: () => 'me')
  ..varianceTolerancePercent = 0
  ..orderOfBill = ((_) => (orderId: 'o', acceptedCents: 6000, acceptedGrossCents: 6330, acceptedLines: 1, currency: 'EUR'))
  ..creditedGoodsOf = ((_) async => goods)
  ..addApprovedBill(_bill(), 's-1')
  ..holdOnVariance('bill-1');

/// Shows the page of [id] in [repo] to a person who records purchases and, with [decides], decides them.
Future<void> _pump(WidgetTester tester, FakePurchaseRepository repo, {String id = 'bill-1', bool decides = true, Size size = const Size(1440, 900)}) => pumpBill(
  tester,
  PurchaseRecord(workspaceId: 'ws', purchaseId: id, held: {'managePurchases', if (decides) 'approveExpenses'}),
  purchases: repo,
  size: size,
  overrides: [
    purchaseApprovalAccessProvider.overrideWith((ref, _) => decides),
    invalidationLookupProvider.overrideWithValue((table, {scopes}) => InvalidationRegistry(moneyInvalidations).lookup(table)),
  ],
);

/// The note of 5.00 for the price of the books, saved in [repo] and applied.
Future<String> _credited(FakePurchaseRepository repo) async {
  final bill = await repo.fetchDetail('ws', 'bill-1');
  final id = await repo.saveDraft('ws', 'r', SupplierCreditNoteDraft.forBill(
    bill, lines: [creditableLinesOf(bill).single.draftOfPrice(500)], reference: 'AV-5', date: DateTime(2026, 12, 20), businessCurrency: 'EUR'));
  await repo.applyCreditNote('ws', id, 1, 'apply');
  return id;
}

Future<PurchaseObligation> _owed(FakePurchaseRepository repo) async => (await repo.fetchDetail('ws', 'bill-1')).obligations.single;

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} px the price is credited, the page says so, and the note is taken back', (tester) async {
      final repo = _demo(goods: (onHandMinor: 0, goneMinor: 0, aboveOrderCents: 500));
      await _pump(tester, repo, size: size);
      await tapBill(tester, 'purchase-claim-credit-demo-payable-bill-1');
      await typeBill(tester, 'credit-note-number', 'AV-5');
      await tapBill(tester, 'credit-note-for-price-0');
      await typeBill(tester, 'credit-note-price-0', '5.00');
      await tapBill(tester, 'credit-note-apply');
      expect(((await _owed(repo)).state, (await _owed(repo)).remainingCents), (ObligationState.open, 6330));

      expect(find.textContaining('No goods go back'), findsOneWidget);
      expect(find.text('The value of the stock stays: the goods are counted at the price of the order.'), findsOneWidget);

      await tapBill(tester, 'credit-note-take-back');
      final save = find.descendant(of: find.byType(TakeBackCreditNoteDialog), matching: billField('credit-note-take-back-save'));
      expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'a reason is asked for');
      await typeBill(tester, 'credit-note-take-back-reason', 'Wrong bill');
      await tapBill(tester, 'credit-note-take-back-save');
      expect(find.byType(TakeBackCreditNoteDialog), findsNothing);
      expect(billField('credit-note-take-back'), findsNothing);
      expect(((await _owed(repo)).state, (await _owed(repo)).remainingCents), (ObligationState.held, 6858));
      await tapBill(tester, 'credit-note-corrected-bill');
      expect(find.textContaining('5.28 · Withdrawn'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the page says what the goods there and the goods sold lost, and what stays', (tester) async {
    for (final (goods, said) in <(CreditedGoods?, List<String>)>[
      ((onHandMinor: 300, goneMinor: 200, aboveOrderCents: 0), ['The goods in stock are worth €3.00 less.', 'The goods sold or used since cost €2.00 less.']),
      ((onHandMinor: 100, goneMinor: 0, aboveOrderCents: 400), ['The goods in stock are worth €1.00 less.']),
      ((onHandMinor: 0, goneMinor: 0, aboveOrderCents: 0), ['The value of the stock does not change.']),
      (null, []),
    ]) {
      final repo = _demo(goods: goods);
      await _pump(tester, repo, id: await _credited(repo));
      expect([for (final (i, _) in said.indexed) tester.widget<Text>(billField('credit-note-goods-$i')).data], said);
      expect(billField('credit-note-goods-${said.length}'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('who decides no purchases is offered nothing to take back', (tester) async {
    final repo = _demo();
    await _pump(tester, repo, id: await _credited(repo), decides: false);
    expect(find.textContaining('No goods go back'), findsOneWidget);
    expect(billField('credit-note-take-back'), findsNothing);
  });

  test('why a note stays is said in words of its own', () {
    registerMoneyRefusals();
    final en = AppLocalizationsEn();
    String? says(String code, String details) => knownRefusalText(en, PostgrestException(message: 'x', code: code, details: details));
    expect(says(DkCode.dkg11, '{"field": "credit", "reason": "used"}'), en.refusalSupplierCreditNoteUsed);
    expect(says(DkCode.dkb08, '{"day": "2026-10-12", "what": "credit_note"}'), en.refusalSupplierCreditNoteClosedPeriod);
    expect(says(DkCode.dkb08, '{"what": "payment"}'), en.refusalBooksClosedPeriodDated);
  });
}
