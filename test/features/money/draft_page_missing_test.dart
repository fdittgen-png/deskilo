// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a half written quote or order: Send and Confirm send nothing, name the line and what to fill in, and lead
// to the editor with the cursor in that field.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'unfinished_draft_bench.dart';

void main() {
  final l10n = AppLocalizationsEn();
  String said(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;

  for (final width in const [390.0, 1440.0]) {
    testWidgets('a quote with a price missing is not sent from its page at $width px', (tester) async {
      final bench = await openUnfinishedDraft(tester, Routes.moneyQuote('quote-1'), width: width);
      await tapDraft(tester, 'quote-send');
      expect(find.byKey(const ValueKey('quote-send-question')), findsNothing, reason: 'nothing can go out yet');
      expect(said(tester, 'quote-said'), l10n.quoteNotSentMissing('2', l10n.lineAskPrice));
      expect((await bench.quotes.quote(bench.workspaceId, 'quote-1')).revisions.last.sent, isFalse);

      await tapDraft(tester, 'quote-show-missing');
      expect(draftField(tester, 'standalone-line-1-price').focusNode.hasFocus, isTrue);
      expect(find.text(l10n.lineAskPrice), findsOneWidget);
    });

    testWidgets('an order with a price missing is not confirmed from its page at $width px', (tester) async {
      final bench = await openUnfinishedDraft(tester, Routes.moneyOrder('order-1'), width: width);
      await tapDraft(tester, 'order-confirm');
      expect(said(tester, 'order-said'), l10n.orderNotConfirmedMissing('2', l10n.lineAskPrice));
      expect((await bench.orders.orderById(bench.workspaceId, 'order-1')).draft, isNotNull);

      await tapDraft(tester, 'order-show-missing');
      expect(draftField(tester, 'standalone-line-1-price').focusNode.hasFocus, isTrue);
      expect(find.text(l10n.lineAskPrice), findsOneWidget);
    });
  }

  testWidgets('the editor opened without the wish to be led puts the cursor nowhere', (tester) async {
    await openUnfinishedDraft(tester, Routes.moneyQuoteEdit('quote-1'), width: 390);
    expect(draftField(tester, 'standalone-line-1-price').focusNode.hasFocus, isFalse);
  });
}
