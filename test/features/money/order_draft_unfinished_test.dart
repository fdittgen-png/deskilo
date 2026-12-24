// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order half written is saved, left, opened again with what is missing said at its field, not confirmed while a price
// is open, then completed and confirmed.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'unfinished_draft_bench.dart';

void main() {
  final l10n = AppLocalizationsEn();
  final price = find.byKey(const ValueKey('standalone-line-1-price'));
  String said(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('order-said'))).data!;

  for (final width in const [390.0, 1440.0]) {
    testWidgets('an order is saved unfinished, opened again, completed and confirmed at $width px', (tester) async {
      final bench = await openUnfinishedDraft(tester, Routes.moneyOrderEdit('order-1'), width: width);
      Future<CustomerOrder> stored() => bench.orders.orderById(bench.workspaceId, 'order-1');

      await tapDraft(tester, 'order-save-draft');
      expect(said(tester), l10n.draftSavedMissing('2', l10n.lineAskPrice));
      await tapDraft(tester, 'order-editor-close');
      expect(find.byKey(const ValueKey('order-total-open')), findsOneWidget, reason: 'the page says why no total stands');

      // at the desk only the main action stands in the bar, the others behind More
      if (width > 600) await tapDraft(tester, 'order-more');
      await tapDraft(tester, 'order-edit');
      expect(draftField(tester, 'standalone-line-1-price').controller.text, '', reason: 'left out, never 0');
      expect(find.descendant(of: price, matching: find.text(l10n.lineAskPrice)), findsOneWidget);
      expect(find.text(l10n.lineAskPrice), findsOneWidget, reason: 'the mug has its price');
      expect(find.byKey(const ValueKey('order-total-open')), findsOneWidget);

      await tapDraft(tester, 'order-confirm-now');
      expect(said(tester), l10n.orderNotConfirmedMissing('2', l10n.lineAskPrice));
      expect((await stored()).status, OrderStatus.draft);
      await tapDraft(tester, 'order-show-missing');
      expect(draftField(tester, 'standalone-line-1-price').focusNode.hasFocus, isTrue);

      await tester.enterText(price, '24');
      await settleDraft(tester);
      expect(find.text(l10n.lineAskPrice), findsNothing);
      expect(find.byKey(const ValueKey('order-total-open')), findsNothing);
      await tapDraft(tester, 'order-confirm-now');
      expect((await stored()).status, OrderStatus.confirmed);
      expect((await stored()).current!.lines.map((l) => (l.description, l.unitPrice)), [('Mug', '8'), ('Apron', '24')]);
    });
  }
}
