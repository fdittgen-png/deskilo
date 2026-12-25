// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me's menus (docs/design/ME_DESIGN_LANGUAGE.md §5.6, §6): a menu opens at its button and answers the keyboard; a choice
// with a title opens in the panel. A screen reader hears which entry holds and which cannot be used, and closing a menu
// chooses nothing.
import 'package:deskilo/core/ui/board/board_tools.dart';
import 'package:deskilo/core/ui/me_kit/me_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart' show ToolbarRoom;

import 'me_host.dart';

const _entries = [
  MeMenuEntry<int?>(key: ValueKey('owner'), value: 9, enabled: false, child: Text('Not for you')),
  MeMenuEntry<int?>(key: ValueKey('hand'), value: 1, checked: true, child: Text('By hand')),
  MeMenuEntry<int?>(key: ValueKey('none'), value: null, checked: false, child: Text('No order')),
];

Widget _menu(List<int?> picked, {String? words, Widget? note}) => Scaffold(
  body: Center(
    child: MeMenuButton<int?>(
      key: const ValueKey('menu'),
      tooltip: 'Sort my places',
      words: words,
      note: note,
      entries: _entries,
      onSelected: picked.add,
    ),
  ),
);

/// One [key] pressed, and what it opens or closes at rest.
Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

final _open = find.byKey(const ValueKey('hand'));

void main() {
  for (final width in const [390.0, 1440.0]) {
    testWidgets('at $width: the keyboard opens the menu, walks it, chooses, and Esc closes it', (tester) async {
      final picked = <int?>[];
      await pumpInMe(tester, width: width, _menu(picked));
      await _press(tester, LogicalKeyboardKey.tab);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_open, findsOneWidget);
      // the first entry that can be used holds the focus
      await _press(tester, LogicalKeyboardKey.enter);
      expect(picked, [1]);
      expect(_open, findsNothing);

      await tester.tap(find.byKey(const ValueKey('menu')));
      await tester.pumpAndSettle();
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(picked, [1, null], reason: 'an entry without a value is a choice too');

      await tester.tap(find.byKey(const ValueKey('menu')));
      await tester.pumpAndSettle();
      await _press(tester, LogicalKeyboardKey.escape);
      expect(_open, findsNothing);
      expect(picked, hasLength(2), reason: 'closing chooses nothing');
    });
  }

  testWidgets('it closes when another page takes the place of its own', (tester) async {
    final shown = ValueNotifier(true);
    addTearDown(shown.dispose);
    await pumpInMe(
      tester,
      ValueListenableBuilder(
        valueListenable: shown,
        child: _menu([]),
        builder: (_, on, page) => Offstage(offstage: !on, child: TickerMode(enabled: on, child: page!)),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('menu')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_open, findsOneWidget);
    shown.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('hand'), skipOffstage: false), findsNothing);
  });

  testWidgets('it opens where it was asked for, and its button closes it again', (tester) async {
    await pumpInMe(tester, width: 1440, _menu([]));
    await tester.tap(find.byTooltip('Sort my places'));
    await tester.pumpAndSettle();
    final button = tester.getRect(find.byKey(const ValueKey('menu'))), first = tester.getRect(_open);
    expect((first.left - button.left).abs(), lessThan(80));
    expect(first.top - button.bottom, inInclusiveRange(0, 80));
    await tester.tapAt(button.center);
    await tester.pumpAndSettle();
    expect(_open, findsNothing);
  });

  testWidgets('a screen reader hears the choice that holds and the entry that cannot be used', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpInMe(tester, _menu([]));
    await tester.tap(find.byTooltip('Sort my places'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(_open),
      isSemantics(label: 'By hand', hasCheckedState: true, isChecked: true, isEnabled: true, hasTapAction: true),
    );
    expect(tester.getSemantics(find.byKey(const ValueKey('owner'))), isSemantics(label: 'Not for you', isEnabled: false));
    expect(tester.getSize(_open).height, greaterThanOrEqualTo(48));
    expect(find.descendant(of: _open, matching: find.byIcon(Icons.check_rounded)), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a button says what holds; a fact over the entries cannot be chosen', (tester) async {
    final semantics = tester.ensureSemantics(), picked = <int?>[];
    await pumpInMe(tester, _menu(picked, words: 'By hand', note: const Text('Moved by you')));
    expect(find.text('By hand'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('menu'))).height, greaterThanOrEqualTo(48));
    expect(tester.getSemantics(find.text('By hand')), isSemantics(isButton: true, tooltip: 'Sort my places'));
    await tester.tap(find.byKey(const ValueKey('menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Moved by you'));
    await tester.pumpAndSettle();
    expect(picked, isEmpty);
    semantics.dispose();
  });

  testWidgets('a choice with a title answers what was chosen, a null value too, and nothing when it is closed', (
    tester,
  ) async {
    for (final width in const [390.0, 1440.0]) {
      final answers = <(int?,)?>[];
      await pumpInMe(
        tester,
        width: width,
        opener('ask', (context) async => answers.add(await MeChoiceSheet.show<int?>(context, title: 'Order', entries: _entries))),
      );
      Future<void> ask() async {
        await tester.tap(find.text('ask'));
        await tester.pumpAndSettle();
        expect(find.descendant(of: find.byKey(const ValueKey('me-choice')), matching: find.text('Order')), findsOneWidget);
      }

      await ask();
      await tester.tap(find.byKey(const ValueKey('none')));
      await tester.pumpAndSettle();
      await ask();
      await tester.tap(find.byKey(const ValueKey('me-choice-close')));
      await tester.pumpAndSettle();
      await ask();
      await _press(tester, LogicalKeyboardKey.enter);
      expect(answers, [(null,), null, (1,)], reason: 'at $width; the keyboard has the first entry that can be used');
    }
  });

  testWidgets('the tools behind the three dots answer the keyboard as every menu does', (tester) async {
    final done = <String>[];
    await pumpInMe(
      tester,
      Scaffold(
        body: BoardTools(
          room: ToolbarRoom.menus,
          tools: [
            for (final name in ['first', 'second'])
              BoardTool(toolKey: name, icon: Icons.add, label: name, onPressed: () => done.add(name)),
          ],
        ),
      ),
    );
    Future<void> open() async {
      await tester.tap(find.byKey(const ValueKey('board-tools-more')));
      await tester.pumpAndSettle();
      expect(find.text('first'), findsOneWidget);
    }

    await open();
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('first'), findsNothing);
    await open();
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(done, ['second']);
  });
}
