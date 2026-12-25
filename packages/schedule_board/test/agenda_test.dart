// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The list: a line keeps its button beside its words as long as both have room, its parts stand under each other where the
// window is wide, and days without anything lead on.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import 'support.dart';

/// A clock of twelve hours, whose times are longer than those of a day's twenty-four.
class _HalfDays extends BoardWords {
  const _HalfDays(super.dates);

  @override
  String time(int minute) => '${minute ~/ 60 % 12}:${'${minute % 60}'.padLeft(2, '0')} ${minute < 720 ? 'AM' : 'PM'}';
}

/// "All day" in one long word, as in German.
class _OneWord extends BoardWords {
  const _OneWord(super.dates);

  @override
  String get allDay => 'Ganztägig';
}

void main() {
  final yoga = item('Yoga', place(tuesday, 600, 660), detail: 'Ana, Studio 1\nBeginner, 3 places left\n€15.00');
  final pilates = item('Pilates', place(tuesday, 720, 780), detail: 'Ben, Hall\nfull');

  Future<BoardController> list(
    WidgetTester tester,
    List<BoardItem<String>> items, {
    required Size size,
    double textScale = 1,
    TextDirection direction = TextDirection.ltr,
    Day? day,
    BoardPeriod period = BoardPeriod.week,
  }) async {
    final controller = BoardController(anchor: day ?? tuesday, period: period, form: BoardForm.list);
    addTearDown(controller.dispose);
    await pumpBoard(
      tester,
      ScheduleBoard<String>(
        controller: controller,
        items: items,
        action: (_, item) =>
            TextButton(onPressed: () {}, child: Text(item.id == 'Yoga' ? 'Book' : 'Join the waiting list')),
        sign: (item) => item.id == 'Yoga' ? Icons.check : null,
      ),
      size: size,
      textScale: textScale,
      direction: direction,
    );
    return controller;
  }

  testWidgets('with room to spare the parts of the lines stand under each other, whatever their buttons say', (
    tester,
  ) async {
    await list(tester, [yoga, pilates], size: const Size(1100, 700));
    double left(String words) => tester.getTopLeft(find.text(words)).dx;
    expect(left('Ben, Hall'), left('Ana, Studio 1'));
    expect(left('full'), left('Beginner, 3 places left'));
    expect(left('full'), greaterThan(left('Ben, Hall')));
    expect(
      tester.getTopRight(find.widgetWithText(TextButton, 'Book')).dx,
      tester.getTopRight(find.widgetWithText(TextButton, 'Join the waiting list')).dx,
    );
  });

  testWidgets('on a phone the parts stand below each other and the button at the end of the line', (tester) async {
    await list(tester, [yoga], size: const Size(390, 700));
    expect(tester.getTopLeft(find.text('€15.00')).dx, tester.getTopLeft(find.text('Ana, Studio 1')).dx);
    final button = tester.getRect(find.widgetWithText(TextButton, 'Book'));
    expect(button.left, greaterThan(tester.getTopRight(find.text('Beginner, 3 places left')).dx));
    expect(button.top, lessThan(tester.getBottomLeft(find.text('€15.00')).dy), reason: 'beside its words');
  });

  for (final direction in TextDirection.values) {
    testWidgets('where a button would leave the words too little it goes below them, ${direction.name}', (
      tester,
    ) async {
      await list(tester, [pilates], size: const Size(320, 700), textScale: 1.6, direction: direction);
      final button = tester.getRect(find.widgetWithText(TextButton, 'Join the waiting list'));
      expect(button.top, greaterThanOrEqualTo(tester.getBottomLeft(find.text('full')).dy));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an hour stands on one line in the words of the reader\'s clock, and the bars in one line', (tester) async {
    final controller = BoardController(anchor: tuesday, period: BoardPeriod.week, form: BoardForm.list);
    addTearDown(controller.dispose);
    final late = item('Late', place(tuesday, 22 * 60 + 45, 23 * 60));
    await pumpBoard(
      tester,
      BoardScope(
        words: (context) => _HalfDays(MaterialLocalizations.of(context)),
        now: () => now,
        child: ScheduleBoard<String>(controller: controller, items: [yoga, late]),
      ),
      size: const Size(390, 700),
    );
    final early = tester.getRect(find.text('10:00 AM')), evening = tester.getRect(find.text('10:45 PM'));
    expect(evening.height, early.height);
    expect(early.height, lessThan(24), reason: 'on one line');
    expect(tester.getTopLeft(find.text('Late')).dx, tester.getTopLeft(find.text('Yoga')).dx);
    expect(tester.takeException(), isNull);
  });

  for (final width in const [390.0, 1100.0]) {
    testWidgets('at $width: a line opens on its words, and all of it lights up, with its button', (tester) async {
      final done = <String>[];
      final controller = BoardController(anchor: tuesday, period: BoardPeriod.week, form: BoardForm.list);
      addTearDown(controller.dispose);
      await pumpBoard(
        tester,
        ScheduleBoard<String>(
          controller: controller,
          items: [yoga],
          onOpen: (item) => done.add('open ${item.id}'),
          action: (_, item) => TextButton(onPressed: () => done.add('book ${item.id}'), child: const Text('Book')),
        ),
        size: Size(width, 700),
      );
      await tester.tap(find.text('Yoga'));
      expect(done, ['open Yoga']);
      await tester.tap(find.text('Book'));
      expect(done, ['open Yoga', 'book Yoga'], reason: 'its button does its own thing');
      final ink = find.byType(LineInk), box = tester.renderObject<RenderBox>(ink);
      final lit = tester.widget<LineInk>(ink).getRectCallback(box)();
      final button = tester.getRect(find.widgetWithText(TextButton, 'Book'));
      expect(lit.contains(box.globalToLocal(button.center)), isTrue);
    });
  }

  for (final form in [BoardForm.times, BoardForm.list]) {
    testWidgets('the word for all day stays whole beside the hours and before a line: ${form.name}', (tester) async {
      final controller = BoardController(anchor: tuesday, period: BoardPeriod.week, form: form);
      addTearDown(controller.dispose);
      final whole = Placement(start: at(tuesday, 0), end: at(tuesday + 1, 0), allDay: true);
      await pumpBoard(
        tester,
        ScheduleBoard<String>(controller: controller, items: [item('Fair', whole)]),
        size: const Size(390, 700),
        words: (context) => _OneWord(MaterialLocalizations.of(context)),
      );
      final word = tester.renderObject<RenderParagraph>(find.text('Ganztägig'));
      expect(word.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(word.size.width));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the sign of the host stands before the title', (tester) async {
    await list(tester, [yoga, pilates], size: const Size(390, 700));
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(tester.getTopRight(find.byIcon(Icons.check)).dx, lessThan(tester.getTopLeft(find.text('Yoga')).dx));
  });

  testWidgets('a day without anything leads to the next one that has something', (tester) async {
    final off = item('Off', place(tuesday + 1, 600, 660), status: ItemStatus.cancelled);
    final later = item('Later', place(tuesday + 9, 600, 660));
    final controller = await list(
      tester,
      [off, later],
      size: const Size(390, 700),
      day: tuesday,
      period: BoardPeriod.day,
    );
    final words = BoardWords(await DefaultMaterialLocalizations.load(const Locale('en')));
    await tester.tap(find.text(words.nextOn(tuesday + 9)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(controller.anchor, tuesday + 9);
    expect(find.text('Later'), findsOneWidget);
  });

  testWidgets('where nothing follows, nothing is promised', (tester) async {
    await list(tester, const [], size: const Size(390, 700));
    expect(find.byType(TextButton), findsNothing);
  });
}
