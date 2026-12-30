// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the card sales in German with text at twice the size, on a phone,
// a tablet and at a desk: the choice with its question, and the taking back.
import 'package:deskilo/features/money/application/bank_till_card_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_review_sending.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_till_cards_page.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/supplier_refund_bank.dart' show refundLine;
import '../support/till_cards_bank.dart';

void main() {
  /// Opens the page of the first movement of [bank] at [width].
  Future<void> open(WidgetTester tester, CardsBank bank, double width) async {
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
              onPressed: () => showBankTillCards(
                context,
                line: line,
                commands: BankTillCardCommands(bank),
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
    testWidgets('at $width the days, the question and the buttons are all within reach', (tester) async {
      await open(tester, await cardsBank([72563]), width);
      for (final day in ['2026-10-31', '2026-11-01']) {
        final row = find.byKey(ValueKey('bank-card-day-t1-$day'));
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
      }
      for (final key in ['bank-cards-sum', 'bank-cards-fee', 'bank-cards-rest', 'bank-cards-match']) {
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(key)).hitTestable(), findsOneWidget, reason: key);
      }
      expect(find.textContaining(RegExp('4[.,]37')), findsWidgets);
    });

    testWidgets('at $width the paid days are taken back', (tester) async {
      final bank = await cardsBank([72563]);
      await bank.matchTillCards((await refundLine(bank, 1)).id, days: cardWeekend, feeCents: 437, restOpen: false, requestId: 'r');
      await open(tester, bank, width);
      for (final key in ['bank-cards-charge', 'bank-cards-reason', 'bank-cards-take-back']) {
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(key)).hitTestable(), findsOneWidget, reason: key);
      }
    });
  }
}
