// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's money on the bank page when something is in the way: a match the
// server refuses, the bill that waits and the way to it, a page that is being
// filmed, and a person who may not read bills.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart' show PurchaseRecord;
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/supplier_refund_bank.dart';

void main() {
  late FakeBankStatementRepository bank;

  setUp(() async => bank = await refundBank());

  test('each refusal of a match and of its undo has its own words in every language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      String words(String code, String? details) => FeatureRefusals.wordsFor(l10n, code, details) ?? '';
      final said = {
        words(DkCode.dkb02, '{"field": "credit", "reason": "nothing_left"}'),
        words(DkCode.dkb02, '{"field": "reason", "reason": "required"}'),
        words(DkCode.dkb08, '{"day": "2026-11-03", "what": "refund"}'),
        words(DkCode.dkb06, '{"day": "2026-11-03", "what": "refund"}'),
        words(DkCode.dkb02, null),
        words(DkCode.dkb08, '{"day": "2026-11-03", "what": "payment"}'),
      };
      expect(said, hasLength(6), reason: '$locale: no two of them say the same');
      expect(said.where((w) => w.isEmpty || w.contains('DKB') || w.contains('nothing_left')), isEmpty, reason: '$locale');
    }
  });

  for (final width in [390.0, 1440.0]) {
    for (final (why, stop, words) in [
      (
        'nothing left',
        (FakeBankStatementRepository b) => (b.bills! as RefundPurchases).back['another movement'] = 9759,
        'Nothing is left of this credit note',
      ),
      (
        'a closed period',
        (FakeBankStatementRepository b) => b.booksClosedThrough = DateTime(2026, 11, 30),
        'This movement is dated inside a closed period of the books, so it cannot be matched',
      ),
    ]) {
      testWidgets('at $width a match refused for $why says so, and the movement stays open', (tester) async {
        await pumpRefundPage(tester, bank, width: width);
        await tapRefundLine(tester, bank, 1);
        stop(bank);
        await tester.tap(find.byKey(const ValueKey('bank-refund-credit-c1')));
        await tester.pumpAndSettle();
        expect(find.textContaining(words), findsOneWidget);
        expect(find.textContaining('DKB'), findsNothing);
        final line = await refundLine(bank, 1);
        expect(line.status, BankLineStatus.open);
        expect(line.supplierMoney.refunds, isEmpty);
        expect(find.byKey(ValueKey('bank-line-tile-${line.id}')), findsOneWidget, reason: 'the page is where it was');
      });
    }

    testWidgets('at $width "Open the bill" leads to the page of the bill, and Back returns to the movement', (tester) async {
      final asked = <String>[];
      await pumpRefundPage(tester, bank, width: width, overrides: [
        purchaseDetailProvider.overrideWith((ref, key) async {
          asked.add(key.purchaseId);
          return const PurchaseDetail(
            summary: PurchaseSummary(
              id: 'b2', kind: PurchaseKind.bill, state: PurchaseState.approved, category: '', reference: 'FN-9',
              currency: 'EUR', grossCents: 4990,
            ),
            revision: 1, lines: [], sources: [], supplierName: 'Fibre Nord', supplierNumber: 'S-1',
          );
        }),
      ]);
      await tapRefundLine(tester, bank, 3);
      expect(asked, isEmpty);
      await tester.tap(find.byKey(const ValueKey('bank-out-open-waiting-b2')));
      await tester.pumpAndSettle();
      expect(asked.toSet(), {'b2'});
      expect(find.byKey(const ValueKey('purchase-total')), findsOneWidget);
      expect(find.textContaining('FN-9'), findsWidgets);
      expect(find.byType(PurchaseRecord), findsOneWidget, reason: 'the page of the bill, not a sheet over the movements');
      expect(find.byKey(const ValueKey('bank-out-review')), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(PurchaseRecord), findsNothing);
      expect(find.byKey(const ValueKey('bank-out-waiting-b2')), findsOneWidget, reason: 'the same movement stands open again');
    });

    testWidgets('at $width a page being filmed never shows the name of the supplier', (tester) async {
      final filming = [
        recordingPrivacyProvider.overrideWithValue(true),
        workspaceMembersProvider.overrideWith((ref) async => const []),
        memberNamesProvider.overrideWith((ref) async => const {}),
      ];
      void hidden(String where) =>
          expect(find.textContaining(RegExp('fibre nord', caseSensitive: false)), findsNothing, reason: where);
      await pumpRefundPage(tester, bank, width: width, overrides: filming);
      hidden('the movements');
      await tapRefundLine(tester, bank, 1);
      expect(find.textContaining('credit note GS-7'), findsOneWidget);
      hidden('the credit offered');
      await tester.tap(find.byKey(const ValueKey('bank-refund-credit-c1')));
      await tester.pumpAndSettle();
      expect((await refundLine(bank, 1)).status, BankLineStatus.matched, reason: 'the match itself is a real one');
      hidden('the movement matched');
      await tapRefundLine(tester, bank, 3);
      expect(find.byKey(const ValueKey('bank-out-waiting-b2')), findsOneWidget);
      hidden('the bill that waits');
    });

    testWidgets('at $width somebody who may not read bills is not told of the one that waits', (tester) async {
      bank.mayOpenBills = () => false;
      await pumpRefundPage(tester, bank, width: width);
      await tapRefundLine(tester, bank, 3);
      expect(find.byKey(const ValueKey('bank-out-none')), findsOneWidget);
      expect(find.byKey(const ValueKey('bank-out-record-bill')), findsOneWidget);
      expect(find.textContaining('FN-9'), findsNothing);
      expect(find.text('Open the bill'), findsNothing);
    });
  }
}
