// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The steps of "The bill is right and paid" without a page: what stops them before anything is sent.
import 'dart:async';

import 'package:deskilo/features/money/application/bank_bill_paid.dart';
import 'package:deskilo/features/money/application/bank_import_commands.dart';
import 'package:deskilo/features/money/application/purchase_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:flutter_test/flutter_test.dart';

import '../purchase_bill_form_kit.dart' show oneLineBill;
import '../support/paid_bill_bank.dart';

/// The steps for the only bill of [business].
BankBillPaid _steps(PaidBillBusiness business, String purchaseId) => BankBillPaid(
  workspaceId: 'ws',
  purchaseId: purchaseId,
  purchases: PurchaseCommands(business.purchases),
  decisions: business.purchases,
  bank: BankImportCommands(business.bank),
  readBill: () => business.purchases.fetchDetail('ws', purchaseId),
  readLine: business.line,
);

void main() {
  /// The bill of 793.43 in [currency] that Olga typed, and its id.
  Future<(String, PurchaseBillDraft)> typed(PaidBillBusiness business, {String? currency}) async {
    final draft = oneLineBill(
      grossCents: 79343, supplierId: 's-1', reference: ' AN-7 ', originalDate: DateTime(2026, 11, 3), currency: currency,
    );
    return (await business.purchases.saveDraft('ws', 'save-1', draft), draft);
  }

  /// Where the only bill of [business] stands.
  PurchaseState stateOf(PaidBillBusiness business) => business.purchases.documents.single.summary.state;

  for (final (bill, account) in const [('CHF', 'EUR'), (null, 'CHF')]) {
    test('a bill in ${bill ?? 'the own currency'} is neither sent nor approved for a movement in $account', () async {
      final business = PaidBillBusiness(currency: account);
      await business.importMovement();
      final (id, draft) = await typed(business, currency: bill);
      final steps = _steps(business, id);
      final status = await steps.run(BillAsSeen.entered(id, draft), line: await business.line(), ownCurrency: 'EUR');
      expect((status, steps.stop), (null, BillPaidStop.otherCurrency));
      expect((stateOf(business), business.purchases.approvals), (PurchaseState.draft, 0));
    });
  }

  test('the bill just typed is approved and matched, also when it names the own currency or none', () async {
    final business = PaidBillBusiness();
    await business.importMovement();
    final (id, draft) = await typed(business);
    final status = await _steps(business, id).run(BillAsSeen.entered(id, draft), line: await business.line(), ownCurrency: 'EUR');
    expect((status, stateOf(business)), (BankLineStatus.reconciled, PurchaseState.approved));
  });

  test('a bill changed right after it was typed is not sent', () async {
    final business = PaidBillBusiness();
    await business.importMovement();
    final (id, draft) = await typed(business);
    business.purchases.changeSupplier();
    final steps = _steps(business, id);
    await steps.run(BillAsSeen.entered(id, draft), line: await business.line(), ownCurrency: 'EUR');
    expect((steps.stop, stateOf(business)), (BillPaidStop.changed, PurchaseState.draft));
  });

  test('a bill saved again since the page showed it is not sent, although its total, supplier, number and date are the same', () async {
    final business = PaidBillBusiness();
    await business.importMovement();
    final (id, draft) = await typed(business);
    final shown = BillAsSeen.read(await business.purchases.fetchDetail('ws', id));
    await business.purchases.saveDraft('ws', 'save-2', oneLineBill(
      grossCents: 79343, supplierId: 's-1', reference: draft.reference, originalDate: draft.originalDate,
      description: 'Another line', purchaseId: id, expectedRevision: 1,
    ));
    final steps = _steps(business, id);
    await steps.run(shown, line: await business.line(), ownCurrency: 'EUR');
    expect((steps.stop, stateOf(business)), (BillPaidStop.changed, PurchaseState.draft));
  });

  test('a repeat stays with the bill of the first run: one changed in between is not sent, the run after it is', () async {
    final business = PaidBillBusiness()..purchases.refuseSending = true;
    await business.importMovement();
    final (id, draft) = await typed(business);
    final steps = _steps(business, id);
    final line = await business.line();
    await expectLater(steps.run(BillAsSeen.entered(id, draft), line: line, ownCurrency: 'EUR'), throwsA(isA<TimeoutException>()));
    await business.purchases.changeTax();
    final now = BillAsSeen.read(await business.purchases.fetchDetail('ws', id));
    await steps.run(now, line: line, ownCurrency: 'EUR');
    expect((steps.stop, stateOf(business)), (BillPaidStop.changed, PurchaseState.draft));
    expect(await steps.run(now, line: line, ownCurrency: 'EUR'), BankLineStatus.reconciled);
  });

  test('a draft saved again is bound to its next revision', () async {
    final business = PaidBillBusiness();
    await business.importMovement();
    final (id, _) = await typed(business);
    final again = oneLineBill(
      grossCents: 79343, supplierId: 's-1', reference: 'AN-8', originalDate: DateTime(2026, 11, 3), purchaseId: id, expectedRevision: 1,
    );
    await business.purchases.saveDraft('ws', 'save-2', again);
    final status = await _steps(business, id).run(BillAsSeen.entered(id, again), line: await business.line(), ownCurrency: 'EUR');
    expect(status, BankLineStatus.reconciled);
  });
}
