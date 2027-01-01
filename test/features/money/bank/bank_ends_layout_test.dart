// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every step from a movement to its end on a phone, a tablet and a desk, with text twice as large and in five languages:
// on a phone each step is a sheet, from the tablet on it stands at the right and the movements stay readable at its left.
// Nothing is cut off, and whatever is pressed is at least 48 dp high.
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_line_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../ux/experience_guards.dart' show loadRealFonts;
import 'bank_entries_page.dart';

/// The movements of the statement, by their place in it.
const _charge = 2, _income = 3, _payout = 4, _bookedCharge = 5, _private = 7;

/// What the person does to get to a step.
typedef _Way = Future<void> Function(WidgetTester tester, BankEntriesPage page, {required bool panes});

/// A step of a movement: its name, the way to it, and the widgets it must show. A step on the list itself opens nothing.
typedef _Case = ({String name, _Way way, List<String> shows, bool opens});

/// Opens the ends of the movement [position] of money in.
Future<void> _endsOfMoneyIn(WidgetTester tester, BankEntriesPage page, int position, {required bool panes}) async {
  await page.open(tester, position);
  await page.press(tester, panes ? 'bank-other-end' : 'bank-not-invoice');
}

/// Opens the ends of the charge.
Future<void> _endsOfCharge(WidgetTester tester, BankEntriesPage page) async {
  await page.open(tester, _charge);
  await page.press(tester, 'bank-not-invoice');
}

final List<_Case> _cases = [
  (
    name: 'the list with what is to clarify and the offer of last time',
    way: (tester, page, {required panes}) async {},
    shows: ['bank-lines-to-clarify'],
    opens: false,
  ),
  (
    name: 'the ends of a charge, with last time on top',
    way: (tester, page, {required panes}) => _endsOfCharge(tester, page),
    shows: ['bank-ends-last-time', 'bank-ends-category', 'bank-ends-note', 'bank-match-set-aside', 'bank-ends-book'],
    opens: true,
  ),
  (
    name: 'the ends of interest received',
    way: (tester, page, {required panes}) => _endsOfMoneyIn(tester, page, _income, panes: panes),
    shows: ['bank-ends-invoices', 'bank-match-as-payment', 'bank-match-set-aside', 'bank-ends-book'],
    opens: true,
  ),
  (
    name: 'set aside',
    way: (tester, page, {required panes}) async {
      await _endsOfCharge(tester, page);
      await page.press(tester, 'bank-match-set-aside');
    },
    shows: ['bank-set-aside-kind', 'bank-set-aside-note', 'bank-set-aside-confirm'],
    opens: true,
  ),
  (
    name: 'own money put in, while the books have no account for it',
    way: (tester, page, {required panes}) async {
      await _endsOfMoneyIn(tester, page, _income, panes: panes);
      await page.press(tester, 'bank-match-own-money');
    },
    shows: ['bank-own-no-account', 'bank-own-note', 'bank-own-cancel', 'bank-own-book'],
    opens: true,
  ),
  (
    name: 'own money taken out, set aside as private before',
    way: (tester, page, {required panes}) => page.open(tester, _private),
    shows: ['bank-own-was-private', 'bank-own-no-account', 'bank-own-note', 'bank-own-reopen', 'bank-own-book'],
    opens: true,
  ),
  (
    name: 'the review with the fee',
    way: (tester, page, {required panes}) async {
      await page.open(tester, _payout);
      await page.press(tester, panes ? 'bank-candidate-A1' : 'bank-match-invoice-A1');
      await page.press(tester, 'bank-review-add');
      await page.press(tester, 'bank-match-invoice-B1');
      await page.press(tester, 'bank-review-fee');
    },
    shows: ['bank-review-amount-A1', 'bank-review-amount-B1', 'bank-review-fee', 'bank-match-confirm'],
    opens: true,
  ),
  (
    name: 'the breakdown of a booked charge',
    way: (tester, page, {required panes}) => page.open(tester, _bookedCharge),
    shows: ['bank-entries', 'bank-entries-close'],
    opens: true,
  ),
  (
    name: 'the breakdown of invoices and the fee beside them',
    way: (tester, page, {required panes}) async {
      await page.pay();
      final locale = Localizations.localeOf(tester.element(find.byType(Scaffold).first));
      // What was paid meanwhile is read by a page opened anew.
      await tester.pumpWidget(const SizedBox());
      await page.pump(tester, size: tester.view.physicalSize, scale: 2, panes: panes, locale: locale);
      await page.open(tester, _payout);
    },
    shows: ['bank-allocations', 'bank-allocation-undo-A1', 'bank-allocation-undo-B1', 'bank-allocations-close'],
    opens: true,
  ),
  (
    name: 'the undoing of a booked charge',
    way: (tester, page, {required panes}) async {
      await page.open(tester, _bookedCharge);
      await page.press(tester, 'bank-entry-undo-${(await page.line(_bookedCharge)).booked.entries.single.id}');
    },
    shows: ['bank-entry-undo-reason', 'bank-entry-undo-confirm'],
    opens: true,
  ),
];

extension on BankEntriesPage {
  /// Books the fee of the payout and pays both invoices with it.
  Future<void> pay() async {
    await book(_payout, fee: 500, note: 'As the provider says');
    await bank.allocateLine(
      (await line(_payout)).id,
      parts: [(invoiceId: 'A1', amountCents: 16000, dueCents: 16000), (invoiceId: 'B1', amountCents: 9000, dueCents: 9000)],
      note: '',
      requestId: 'pay',
    );
  }
}

/// The statement: a charge of last month that was booked, the same again, interest, a card payout for two invoices, a
/// booked charge of another kind, a movement put to clarify, and one set aside as private. No account is chosen for own money.
Future<BankEntriesPage> _statement() async {
  final page = await BankEntriesPage.of(const [
    (cents: -1890, month: 9, iban: '', text: 'Account charge'),
    (cents: -1890, month: 10, iban: '', text: 'Account charge'),
    (cents: 320, month: 10, iban: '', text: 'Interest received for the third quarter of the year'),
    (cents: 24500, month: 10, iban: '', text: 'Cards'),
    (cents: -700, month: 10, iban: '', text: 'Card terminal'),
    (cents: 4200, month: 10, iban: '', text: 'Transfer without a name'),
    (cents: -80000, month: 10, iban: '', text: 'To the owner'),
  ]);
  page.bank.ownMoneyAccount = ({required isMoneyIn, required day}) async => const BankOwnAccount(asked: true);
  page
    ..addInvoice('A1', 16000)
    ..addInvoice('B1', 9000);
  await page.book(1);
  await page.book(_bookedCharge, note: 'The terminal of the week of the fair, as the provider says');
  await page.bank.setAside(
    (await page.line(6)).id, kind: BankSetAsideKind.toClarify, note: 'Asked the bank on Monday', requestId: 'wait');
  await page.bank.setAside((await page.line(_private)).id, kind: BankSetAsideKind.private, note: '', requestId: 'private');
  return page;
}

/// Nothing overflows, no text in sight is cut off, and everything pressed is at least 48 dp high.
void _expectReadable(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  for (final text in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
    expect(text.didExceedMaxLines, isFalse, reason: 'cut off: ${text.text.toPlainText()}');
  }
  for (final kind in [ButtonStyleButton, IconButton, CheckboxListTile]) {
    final pressed = find.bySubtype<Widget>().evaluate().where(
      (e) => switch (kind) {
        const (ButtonStyleButton) => e.widget is ButtonStyleButton,
        const (IconButton) => e.widget is IconButton,
        _ => e.widget is CheckboxListTile,
      },
    );
    for (final e in pressed) {
      expect(e.size!.height, greaterThanOrEqualTo(48), reason: '${e.widget.key ?? e.widget}');
    }
  }
}

void main() {
  // What is cut off is measured in the app's font.
  setUpAll(loadRealFonts);

  for (final size in const [Size(768, 1024), Size(1440, 900)]) {
    testWidgets('beside the movement one press opens the ends, and the next books it, at ${size.width.toInt()} px', (tester) async {
      final page = await _statement();
      await page.pump(tester, size: size, panes: true);
      await page.open(tester, _income);
      await page.press(tester, 'bank-other-end');
      expect(find.byKey(const ValueKey('bank-ends')), findsOneWidget);
      await page.press(tester, 'bank-ends-book');
      expect((await page.line(_income)).booked.entries.single.kind, BankEntryKind.income);
      expect(find.byKey(const ValueKey('bank-ends')), findsNothing);
    });
  }

  for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 900)]) {
    final panes = size.width >= 600;
    for (final step in _cases) {
      testWidgets('${step.name} at ${size.width.toInt()} px', (tester) async {
        for (final language in ['en', 'de', 'fr', 'es', 'it']) {
          final page = await _statement();
          await tester.pumpWidget(const SizedBox());
          await page.pump(tester, size: size, scale: 2, panes: panes, locale: Locale(language));
          _expectReadable(tester);
          await step.way(tester, page, panes: panes);
          for (final key in step.shows) {
            final shown = find.byKey(ValueKey(key));
            if (!step.opens && shown.evaluate().isEmpty) {
              await tester.scrollUntilVisible(shown, 60, scrollable: find.byType(Scrollable).first);
            }
            expect(shown, findsOneWidget, reason: '$key in $language');
            await tester.ensureVisible(shown);
            await tester.pumpAndSettle();
            // A heading has room between its two texts.
            final seen = step.opens ? shown : find.descendant(of: shown, matching: find.byType(Text)).first;
            expect(seen.hitTestable(), findsOneWidget, reason: '$key in $language');
          }
          _expectReadable(tester);
          if (!step.opens) continue;
          final sheet = find.byKey(const ValueKey('task-sheet'));
          final beside = find.byKey(const ValueKey('task-side-panel'));
          expect(find.byType(AlertDialog), findsNothing, reason: 'no step is a box over the page');
          expect(panes ? sheet : beside, findsNothing);
          final area = tester.getRect((panes ? beside : sheet).last);
          expect(area.right, size.width);
          if (panes) {
            expect(tester.getRect(find.byType(BankLineTile).first).right, lessThanOrEqualTo(area.left), reason: 'the movements stay readable');
          } else {
            expect((area.left, area.bottom), (0, size.height));
          }
        }
      });
    }
  }
}
