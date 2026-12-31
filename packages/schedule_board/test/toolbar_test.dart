// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line above a board says as much as it has room for and never more: what has no room is folded into a menu that
// keeps the names, and the name of the days is never cut.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import 'support.dart';

Widget _line(BoardController controller, {BoardEditing<String>? editing, List<BoardRowsChoice> rows = const []}) =>
    Align(
      alignment: Alignment.topCenter,
      child: BoardToolbar<String>(
        controller: controller,
        editing: editing,
        rows: rows,
        trailing: (room) => [
          switch (room) {
            ToolbarRoom.names => FilledButton(onPressed: () {}, child: const Text('New booking')),
            ToolbarRoom.signs => IconButton(onPressed: () {}, tooltip: 'New booking', icon: const Icon(Icons.add)),
            ToolbarRoom.menus => IconButton(onPressed: () {}, tooltip: 'More', icon: const Icon(Icons.more_vert)),
          },
        ],
      ),
    );

void main() {
  BoardController week() => BoardController(anchor: tuesday);

  testWidgets('the line says as much as it has room for, and never more', (tester) async {
    final editing = BoardEditing<String>(apply: (change) async => Applied(undo: change.inverse));
    final said = <double, (bool, bool, bool)>{};
    // the letters of a test are as wide as they are high, so a line needs more room here than on a screen
    for (var width = 2000.0; width >= 320; width -= 40) {
      await pumpBoard(tester, _line(week(), editing: editing), size: Size(width, 400));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'at $width');
      said[width] = (
        find.byTooltip('Undo').evaluate().isNotEmpty,
        find.text('New booking').evaluate().isNotEmpty,
        find.text('Month').evaluate().isNotEmpty,
      );
    }
    expect(said[2000], (true, true, true));
    expect(said[320], (false, false, false));
    int first(bool Function((bool, bool, bool) said) gone) =>
        said.keys.firstWhere((width) => gone(said[width]!)).toInt();
    final undo = first((said) => !said.$1), names = first((said) => !said.$2), choices = first((said) => !said.$3);
    expect([undo, names, choices], [undo, names, choices]..sort((a, b) => b - a), reason: 'the choices go last');
    expect(choices, lessThan(names));
  });

  testWidgets('a choice drawn as a sign has its name for a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpBoard(tester, _line(week()), size: const Size(1200, 400));
    expect(find.byIcon(Icons.view_agenda_outlined), findsOneWidget);
    expect(find.bySemanticsLabel('List'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('large letters need more room, and fold the line earlier', (tester) async {
    await pumpBoard(tester, _line(week()), size: const Size(1200, 400));
    expect(find.text('Month'), findsOneWidget);
    await pumpBoard(tester, _line(week()), size: const Size(1200, 400), textScale: 2);
    expect(find.text('Month'), findsNothing);
  });

  testWidgets('the name of the days is never cut: with little room it stands on two lines, in letters one can read', (
    tester,
  ) async {
    for (final (width, textScale) in const [(390.0, 1.0), (390.0, 1.6), (320.0, 2.0)]) {
      await pumpBoard(
        tester,
        BoardToolbar<String>(controller: BoardController(anchor: tuesday)),
        size: Size(width, 200),
        textScale: textScale,
      );
      final name = find.text('Feb 2 –\nFeb 8, 2026'), reason = '$width px, letters x $textScale';
      expect(name, findsOneWidget, reason: reason);
      final button = tester.getRect(find.ancestor(of: name, matching: find.byType(TextButton)));
      expect(button.contains(tester.getTopLeft(name)) && button.contains(tester.getBottomRight(name)), isTrue);
      final drawn = tester.getRect(name).height / tester.getSize(name).height;
      expect(drawn * textScale, greaterThanOrEqualTo(width < 390 ? 0.8 : 1), reason: reason);
    }
  });

  testWidgets('a line gets no higher because the name of the days is long', (tester) async {
    Future<double> height(BoardPeriod period) async {
      await pumpBoard(
        tester,
        BoardToolbar<String>(
          controller: BoardController(anchor: tuesday, period: period),
        ),
        size: const Size(390, 200),
      );
      return tester.getSize(find.byType(BoardToolbar<String>)).height;
    }

    expect(await height(BoardPeriod.week), await height(BoardPeriod.day));
  });

  testWidgets('a longer name of the days changes nothing about the line', (tester) async {
    final controller = week();
    await pumpBoard(tester, _line(controller), size: const Size(1200, 400));
    final before = tester.getTopLeft(find.text('Month'));
    controller.goTo(Day.of(2026, 9, 30));
    await tester.pump();
    expect(tester.getTopLeft(find.text('Month')), before);
  });

  testWidgets('the keyboard goes only to what is seen', (tester) async {
    await pumpBoard(tester, _line(week()), size: const Size(390, 400));
    await tester.pump();
    final seen = <Rect>{};
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (FocusManager.instance.primaryFocus case final focus? when focus.context != null) seen.add(focus.rect);
    }
    expect(seen, isNotEmpty);
    expect(seen.every((rect) => rect.right <= 390), isTrue);
    expect(seen, hasLength(5), reason: 'earlier, later, the days, the view and the menu');
  });

  testWidgets('the choices fold into a menu that changes the board', (tester) async {
    final controller = week();
    await pumpBoard(tester, _line(controller), size: const Size(390, 400));
    await tester.tap(find.byTooltip('View'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(controller.period, BoardPeriod.month);
  });

  testWidgets('that menu answers the keyboard: the arrows walk it, Esc closes it', (tester) async {
    final controller = week();
    await pumpBoard(tester, _line(controller), size: const Size(390, 400));
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byTooltip('View'));
    await tester.pumpAndSettle();
    await press(LogicalKeyboardKey.escape);
    expect(find.text('Month'), findsNothing);
    expect(controller.period, BoardPeriod.week);

    await tester.tap(find.byTooltip('View'));
    await tester.pumpAndSettle();
    for (var i = 0; i < BoardPeriod.values.indexOf(BoardPeriod.month); i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    await press(LogicalKeyboardKey.enter);
    expect(controller.period, BoardPeriod.month);
  });

  testWidgets('a tap on the days asks the host for one, and goes there', (tester) async {
    final controller = week(), asked = <Day>[];
    Day? answer;
    await pumpBoard(
      tester,
      _line(controller),
      size: const Size(1200, 400),
      pickDay: (context, from) async {
        asked.add(from);
        return answer;
      },
    );
    Future<void> tapDays(String name) async {
      await tester.tap(find.widgetWithText(TextButton, name));
      await tester.pump();
    }

    await tapDays('Feb 2 –\nFeb 8, 2026');
    expect(asked, [tuesday]);
    expect(controller.anchor, tuesday, reason: 'no day was chosen');
    answer = Day.of(2026, 5, 20);
    await tapDays('Feb 2 –\nFeb 8, 2026');
    expect(controller.anchor, answer);
  });

  testWidgets('a host without a way to pick a day has days that are read and not pressed', (tester) async {
    await pumpBoard(tester, _line(week()), size: const Size(1200, 400), pickDay: null);
    expect(find.text('Feb 2 –\nFeb 8, 2026'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Feb 2 –\nFeb 8, 2026'), findsNothing);
  });

  testWidgets('a week that stands for every week offers no other days', (tester) async {
    final controller = BoardController.everyWeek();
    await pumpBoard(tester, _line(controller), size: const Size(1200, 400));
    expect(find.text('Today'), findsNothing);
    expect(find.byTooltip('Later'), findsNothing);
    controller.period = BoardPeriod.day;
    await tester.pump();
    await tester.tap(find.byTooltip('Later'));
    expect(controller.anchor, controller.weeks.first + 1);
  });

  group('rows that can stand for more than one thing', () {
    const rows = [
      (id: 'rooms', label: 'Rooms', sign: Icons.meeting_room_outlined),
      (id: 'teachers', label: 'Teachers', sign: Icons.badge_outlined),
    ];

    testWidgets('each is a form of its own, chosen in one step', (tester) async {
      final controller = week();
      var told = 0;
      controller.addListener(() => told++);
      await pumpBoard(tester, _line(controller, rows: rows), size: const Size(1600, 400));
      await tester.tap(find.byTooltip('Teachers'));
      await tester.pump();
      expect((controller.form, controller.rows, told), (BoardForm.resources, 'teachers', 1));
      await tester.tap(find.byTooltip('Rooms'));
      expect((controller.form, controller.rows, told), (BoardForm.resources, 'rooms', 2));
    });

    testWidgets('folded into the menu they keep their names', (tester) async {
      final controller = week();
      await pumpBoard(tester, _line(controller, rows: rows), size: const Size(390, 400));
      await tester.pump();
      await tester.tap(find.byTooltip('View'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Teachers'));
      await tester.pumpAndSettle();
      expect((controller.form, controller.rows), (BoardForm.resources, 'teachers'));
    });
  });
}
