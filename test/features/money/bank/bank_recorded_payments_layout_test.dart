// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a payout's payments in German with text at twice the size, on a phone,
// a tablet and at a desk: the choice with its question, and the taking back.
import 'package:deskilo/features/money/application/bank_recorded_payment_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_recorded_payments_page.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_review_sending.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/recorded_payments_bank.dart';
import '../support/supplier_refund_bank.dart' show refundLine;

void main() {
  /// Opens the page of the first movement of [bank] at [width].
  Future<void> open(WidgetTester tester, PayoutBank bank, double width) async {
    tester.view
      ..physicalSize = Size(width, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final line = await refundLine(bank, 1);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showBankRecordedPayments(
                context,
                line: line,
                commands: BankRecordedPaymentCommands(bank),
                page: BankReviewPage(open: const [], readAgain: () => throw UnimplementedError(), onSettled: (_) {}),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at $width the payments, the question and the buttons are all within reach', (tester) async {
      final bill = FeeBill(
        purchaseId: 'b7', leftCents: 420, day: DateTime.utc(2026, 11), supplier: 'PayPal Europe', reference: 'PP-2026-11',
      );
      await open(tester, await payoutBank([13563], fees: [bill]), width);
      for (final key in ['bank-recorded-payment-p2', 'bank-recorded-sum', 'bank-recorded-fee', 'bank-recorded-bill-b7', 'bank-recorded-match']) {
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(key)).hitTestable(), findsOneWidget, reason: key);
      }
      expect(find.textContaining(RegExp('2[.,]57')), findsWidgets);
    });

    testWidgets('at $width the payments are taken back', (tester) async {
      final bank = await payoutBank([13563]);
      await bank.matchRecordedPayments((await refundLine(bank, 1)).id, paymentIds: const ['p1', 'p3'], feeCents: 257, requestId: 'r');
      await open(tester, bank, width);
      for (final key in ['bank-recorded-charge', 'bank-recorded-reason', 'bank-recorded-take-back']) {
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(key)).hitTestable(), findsOneWidget, reason: key);
      }
    });
  }
}
