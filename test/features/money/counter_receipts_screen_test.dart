// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4185 -- the counter's receipts screen: what the till made, and the sale whose card answer was lost waiting for someone
// who may see the finances. It reads from the counter's book, and a failed read says so in words with a retry. #4576 --
// the Demo's Saturday morning lists its twenty receipts. The text shared from a receipt says a quantity in words and the
// moment of the sale as the page does, never a unit's code or a machine's time.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_saturday.dart';
import 'package:deskilo/core/share/text_sharer.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/presentation/counter_receipts_screen.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/counter_hanging_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_counter_day.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/no_hanging_sales.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

final _en = AppLocalizationsEn();

class _Broken extends DemoTill implements CounterBookPort {
  _Broken() : super(country: 'FR', currency: 'EUR', vatPercent: 20);

  @override
  Future<CounterBook> book(String workspaceId) => throw StateError('no connection');
}

Future<void> _open(WidgetTester tester, CounterBookPort port, Size size, {String language = 'en', List<String>? shared}) async {
  await pumpApp(
    tester,
    const CounterReceiptsScreen(workspaceId: 'ws-1'),
    size: size,
    locale: Locale(language),
    overrides: [
      ...standardTestOverrides(pinFormats: false),
      ...formatPinOverrides(locale: language == 'en' ? 'en_US' : language),
      counterBookPortProvider.overrideWithValue(port),
      counterHangingPortProvider.overrideWithValue(const NoHangingSales()),
      if (shared != null) textSharerProvider.overrideWithValue((text) async => shared.add(text)),
    ],
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

/// What scrolls the receipts themselves: the rows of the table or its cards, not the filter bar above them.
Finder _receiptList() => find.descendant(
  of: find.descendant(of: find.byKey(const ValueKey('counter-receipts')), matching: find.byWidgetPredicate((w) => w is ScrollView)),
  matching: find.byType(Scrollable),
).first;

void main() {
  // the table measures its columns: in the test font every letter is a square
  setUpAll(loadRealFonts);
  for (final (language, piece) in const [('en', '1 piece'), ('de', '1 Stück'), ('fr', '1 pièce')]) {
    testWidgets('a receipt shared in $language says a piece in words and the hour as its page does', (tester) async {
      final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20, clock: () => DateTime.utc(2026, 5, 13, 8));
      final made = await tester.runAsync(() => till.sellForCash('ws-1', 'now', itemId: 'demo-item-milk', name: 'Oat milk'));
      final shared = <String>[];
      await _open(tester, till, const Size(390, 800), language: language, shared: shared);
      final page = tester.widget<Text>(find.byKey(ValueKey('counter-receipt-when-$made'))).data ?? '';
      await tester.ensureVisible(find.byKey(ValueKey('counter-share-$made')));
      await tester.tap(find.byKey(ValueKey('counter-share-$made')));
      await tester.pump();
      final lines = shared.single.split('\n');
      expect(lines, contains(startsWith('$piece Oat milk')));
      expect(page, contains(lines[2]), reason: 'the moment of the sale reads as on the page');
      expect(shared.single, isNot(contains('2026-05-13T')));
    });
  }

  // phone, tablet, desk
  for (final size in const [Size(390, 800), Size(820, 1180), Size(1440, 900)]) {
    group('the receipts at ${size.width.toInt()}', () {
      testWidgets('the sale waiting for a card answer and the cash sale are listed, with their acts', (tester) async {
        final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)..seed();
        await _open(tester, till, size);
        expect(find.text(_en.counterSaleWaitingTitle), findsOneWidget);
        final book = await till.book('ws-1');
        final cash = book.issued.single;
        expect(find.byKey(ValueKey('counter-receipt-${cash.id}')), findsOneWidget);
        expect(find.byKey(ValueKey('counter-correct-${cash.id}')), findsOneWidget);
        final card = book.waiting.single.openAuthorizations.single;
        expect(find.byKey(ValueKey('counter-answer-${card.id}')), findsOneWidget);
      });

      testWidgets('the Demo day reads on the receipts: the service, the declined card paid in cash, the correction', (tester) async {
        final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
        final day = await tester.runAsync(() => runCounterDay(till));
        await _open(tester, till, size);
        expect(find.text(_en.counterSaleWaitingTitle), findsNothing);
        final list = _receiptList();
        for (final id in [day!.serviceSale, day.declinedSale, day.recoveredSale, day.correction]) {
          // from the top each time: the receipts are newest first, and a phone shows a few at once
          await tester.drag(list, const Offset(0, 20000));
          await tester.pump();
          await tester.scrollUntilVisible(find.byKey(ValueKey('counter-receipt-$id')), 300, scrollable: list);
          expect(find.byKey(ValueKey('counter-receipt-$id')), findsOneWidget);
        }
      });

      testWidgets('the Demo Saturday reads on the receipts: the weighed beans, the approved discount, the recovered card', (tester) async {
        // #4576 -- the twenty baskets of the Demo's Saturday morning, listed newest first
        final till = seedDemoSaturday(DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20, drawer: DemoTillDrawer(), clock: () => DateTime.utc(2026, 12, 2, 10)));
        await _open(tester, till, size);
        final list = _receiptList();
        for (final n in const [18, 12, 8, 4, 1]) {
          final row = find.byKey(ValueKey('counter-receipt-demo-receipt-saturday-$n'));
          await tester.scrollUntilVisible(row, 300, scrollable: list);
          expect(row, findsOneWidget);
        }
      });

      testWidgets('#4873: the newest sale first, each with the day and hour it was issued', (tester) async {
        final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20, clock: () => DateTime.utc(2026, 5, 13, 8))
          ..seed();
        final made = await tester.runAsync(
          () => till.sellForCash('ws-1', 'now', itemId: 'demo-item-milk', name: 'Oat milk'),
        );
        await _open(tester, till, size);
        final issued = find.byWidgetPredicate(
          (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('counter-receipt-when-'),
        );
        expect(issued, findsWidgets);
        expect((tester.widget(issued.first).key! as ValueKey<String>).value, 'counter-receipt-when-$made',
            reason: 'the sale just made is the first issued');
        expect(tester.widget<Text>(issued.first).data ?? '', contains('2026'), reason: 'dated on the Demo day');
      });

      testWidgets('a book that cannot be read says so with a retry, and is never shown as empty', (tester) async {
        await _open(tester, _Broken(), size);
        expect(find.text(_en.counterSaleWaitingTitle), findsNothing);
        expect(find.byType(CounterReceiptsScreen), findsOneWidget);
        expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
        expect(find.byKey(const ValueKey('inline-banner-action')), findsOneWidget);
      });
    });
  }
}
