// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dialog that asks which credit of a supplier a movement pays back: what it
// offers, and what each of its answers says.
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_supplier_refund_dialog.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/supplier_refund_bank.dart';

void main() {
  /// Opens the dialog over the movement [line], clicks [control] and gives back what the dialog answered.
  Future<BankSupplierRefundChoice?> answer(
    WidgetTester tester,
    StoredBankLine line,
    String control, {
    bool offerOthers = true,
  }) async {
    BankSupplierRefundChoice? said;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => said = await showBankSupplierRefundDialog(context, line, offerOthers: offerOthers),
              child: const Text('ask'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bank-refund-else')).evaluate().isNotEmpty,
        offerOthers && line.supplierMoney.refunds.isEmpty);
    await tester.tap(find.byKey(ValueKey(control)));
    await tester.pumpAndSettle();
    return said;
  }

  testWidgets('a credit chosen, something else, or nothing at all', (tester) async {
    final line = await refundLine(await refundBank(), 1);
    final chosen = await answer(tester, line, 'bank-refund-credit-c1');
    expect((chosen?.credit?.reference, chosen?.undo), ('GS-7', false));
    expect(await answer(tester, line, 'bank-refund-else'), (credit: null, undo: false));
    expect(await answer(tester, line, 'bank-refund-cancel', offerOthers: false), isNull);
  });

  testWidgets('a movement partly used names the refund it carries and offers to undo it', (tester) async {
    final bank = await refundBank();
    await bank.matchSupplierCredit((await refundLine(bank, 2)).id, creditId: 'c1', requestId: 'r1');
    expect(await answer(tester, await refundLine(bank, 2), 'bank-refund-undo'), (credit: null, undo: true));
  });
}
