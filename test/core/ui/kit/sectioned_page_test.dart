// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sectioned page is laid out from the room it has: a section's name above
// its card in a narrow room, beside it in a wide one; never wider than its
// measure; and a resize between the two keeps what was typed in a section,
// since a section is the same widgets in both.
import 'package:deskilo/core/ui/adaptive/page_measures.dart';
import 'package:deskilo/core/ui/kit/sectioned_page.dart';
import 'package:deskilo/core/ui/me_kit/me_says.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../me_kit/me_host.dart';

Widget _app({ThemeData? theme}) => MaterialApp(
  theme: theme,
  home: Scaffold(
    body: SectionedPage(
      id: 't',
      header: const [Text('Notice', key: ValueKey('notice'))],
      sections: [
        PageSection(
          id: 'a',
          title: 'Section a',
          description: 'What section a is for.',
          action: TextButton(
            key: const ValueKey('add-a'),
            onPressed: () {},
            child: const Text('Add'),
          ),
          padded: true,
          children: const [
            TextField(
              key: ValueKey('field-a'),
              decoration: InputDecoration(labelText: 'Field a'),
            ),
          ],
        ),
        PageSection(
          id: 'b',
          title: 'Section b',
          children: [
            SwitchListTile(
              key: const ValueKey('switch-b'),
              title: const Text('Switch b'),
              value: true,
              onChanged: (_) {},
            ),
          ],
        ),
      ],
      actions: [
        OutlinedButton(
          key: const ValueKey('other'),
          onPressed: () {},
          child: const Text('Other'),
        ),
        FilledButton(
          key: const ValueKey('save'),
          onPressed: () {},
          child: const Text('Save'),
        ),
      ],
    ),
  ),
);

Future<void> _pump(WidgetTester tester, Size size, {ThemeData? theme}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(theme: theme));
  await tester.pumpAndSettle();
}

Rect _rect(WidgetTester tester, String key) =>
    tester.getRect(find.byKey(ValueKey(key)));

void main() {
  testWidgets('in a narrow room a name stands above its card', (tester) async {
    await _pump(tester, const Size(390, 844));
    final name = tester.getRect(find.text('Section a'));
    final card = _rect(tester, 't-card-a');
    expect(name.bottom, lessThanOrEqualTo(card.top));
    expect(card.left, AppSpacingProbe.gutter);
    expect(card.right, 390 - AppSpacingProbe.gutter);
    expect(tester.takeException(), isNull);
  });

  testWidgets('in a wide room a name stands beside its card', (tester) async {
    await _pump(tester, const Size(1440, 900));
    final name = tester.getRect(find.text('Section a'));
    final card = _rect(tester, 't-card-a');
    expect(name.right, lessThan(card.left));
    expect(name.top, greaterThanOrEqualTo(card.top));
    expect(name.top, lessThan(card.bottom));
    // The names of two sections start on one line down the page.
    expect(tester.getRect(find.text('Section b')).left, name.left);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the page is never wider than its measure, and is centred', (
    tester,
  ) async {
    await _pump(tester, const Size(1920, 1080));
    final section = _rect(tester, 't-section-a');
    expect(section.width, SectionedPageMetrics.maxWidth);
    expect(section.left, (1920 - SectionedPageMetrics.maxWidth) / 2);
    // Between the form column and the beside layout, the form column.
    await tester.binding.setSurfaceSize(const Size(700, 900));
    tester.view.physicalSize = const Size(700, 900);
    await tester.pumpAndSettle();
    expect(_rect(tester, 't-section-a').width, kFormColumnWidth);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('in Me the sections are headings on the page, at every width, with everything they hold', (tester) async {
    for (final (size, wide) in [(const Size(390, 844), 390.0), (const Size(1440, 900), kReadingColumnWidth)]) {
      await _pump(tester, size, theme: meTheme());
      expect(tester.widgetList<MeHeading>(find.byType(MeHeading)).map((heading) => heading.text), [
        'Section a',
        'Section b',
      ]);
      expect(find.byType(Card), findsNothing);
      final name = tester.getRect(find.text('Section a')), words = tester.getRect(find.text('What section a is for.'));
      expect(name.bottom, lessThanOrEqualTo(words.top));
      expect(words.bottom, lessThanOrEqualTo(tester.getRect(find.byKey(const ValueKey('field-a'))).top));
      expect(_rect(tester, 't-section-a').width, wide);
      for (final key in ['notice', 'add-a', 'field-a', 'switch-b', 'other', 'save']) {
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a resize keeps what was typed and the focus', (tester) async {
    await _pump(tester, const Size(1440, 900));
    await tester.enterText(find.byKey(const ValueKey('field-a')), 'typed');
    await tester.pump();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('typed'), findsOneWidget);
    final field = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const ValueKey('field-a')),
        matching: find.byType(EditableText),
      ),
    );
    expect(field.focusNode.hasFocus, isTrue);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(find.text('typed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the header is above the sections, the actions under the scroll', (
    tester,
  ) async {
    await _pump(tester, const Size(1440, 400));
    expect(
      _rect(tester, 'notice').bottom,
      lessThanOrEqualTo(_rect(tester, 't-section-a').top),
    );
    final scroll = _rect(tester, 't-sections');
    expect(_rect(tester, 'save').top, greaterThanOrEqualTo(scroll.bottom));
    expect(_rect(tester, 'save').bottom, lessThanOrEqualTo(400));
    // In a wide room the main action ends the page's width, as wide as its
    // word; in a narrow one the actions share the width.
    final page = _rect(tester, 't-section-a');
    expect(_rect(tester, 'save').right, page.right);
    expect(_rect(tester, 'other').right, lessThan(_rect(tester, 'save').left));
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      _rect(tester, 'save').width,
      moreOrLessEquals(_rect(tester, 'other').width, epsilon: 1),
    );
    expect(_rect(tester, 'save').width, greaterThan(150));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a section\'s action stands under its name and is pressed', (
    tester,
  ) async {
    await _pump(tester, const Size(1440, 900));
    final name = tester.getRect(find.text('Section a'));
    final add = _rect(tester, 'add-a');
    expect(add.top, greaterThan(name.bottom));
    expect(add.right, lessThan(_rect(tester, 't-card-a').left));
    await tester.tap(find.byKey(const ValueKey('add-a')));
    expect(tester.takeException(), isNull);
  });

  cardsMain();
}

Widget _cards() => MaterialApp(
  home: Scaffold(
    body: SectionedPage(
      id: 'c',
      layout: SectionLayout.cards,
      sections: [
        for (final id in const ['a', 'b', 'c', 'd'])
          PageSection(
            id: id,
            title: 'Card $id',
            description: 'State of $id',
            children: [ListTile(key: ValueKey('row-$id'), title: Text('Row $id'))],
          ),
      ],
    ),
  ),
);

void cardsMain() {
  testWidgets('#4795 cards: the columns the room holds, each card with its '
      'name, its state line and its entries', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_cards());
    final a = _rect(tester, 'c-section-a');
    // Three columns at 1440: a, b, c on the first row, d under a.
    expect(_rect(tester, 'c-section-b').top, a.top);
    expect(_rect(tester, 'c-section-c').top, a.top);
    expect(_rect(tester, 'c-section-d').left, a.left);
    expect(_rect(tester, 'c-section-d').top, greaterThan(a.bottom));
    final card = find.byKey(const ValueKey('c-section-a'));
    for (final text in ['Card a', 'State of a', 'Row a']) {
      expect(find.descendant(of: card, matching: find.text(text)), findsOneWidget);
    }
    expect(
      tester.getRect(find.text('Card a')).bottom,
      lessThanOrEqualTo(_rect(tester, 'c-card-a').top),
    );
    // One column on a phone, the cards in their order.
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(_rect(tester, 'c-section-b').left, _rect(tester, 'c-section-a').left);
    expect(_rect(tester, 'c-section-b').top, greaterThan(_rect(tester, 'c-section-a').bottom));
    expect(_rect(tester, 'c-section-a').width, 390 - 2 * AppSpacingProbe.gutter);
    expect(tester.takeException(), isNull);
  });

  test('the columns follow the width, never more than the most', () {
    expect(SectionedPageMetrics.columns(358), 1);
    expect(SectionedPageMetrics.columns(700), 2);
    expect(SectionedPageMetrics.columns(1104), 3);
    expect(SectionedPageMetrics.columns(1700), SectionedPageMetrics.maxColumns);
  });
}

/// The page's gutter in a narrow room.
abstract final class AppSpacingProbe {
  static const double gutter = 16;
}
