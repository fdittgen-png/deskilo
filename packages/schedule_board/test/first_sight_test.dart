// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a board shows when it is opened: nothing cut in two, the day looked at in sight, and as much of the days as there is
// room for.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import 'support.dart';

ScrollPosition _scroll(WidgetTester tester, Axis axis) => tester
    .stateList<ScrollableState>(find.byType(Scrollable))
    .firstWhere((state) => axisDirectionToAxis(state.axisDirection) == axis)
    .position;

Finder _tile(String id) => find.byKey(ValueKey((id, true)));

class _TwiceTwelve extends BoardWords {
  const _TwiceTwelve(super.dates);

  @override
  String time(int minute) => dates.formatTimeOfDay(TimeOfDay(hour: minute ~/ 60 % 24, minute: minute % 60));
}

void main() {
  ScheduleBoard<String> board(
    BoardController controller, {
    List<BoardItem<String>> items = const [],
    List<BoardResource> rooms = const [],
  }) => ScheduleBoard<String>(controller: controller, items: items, resources: rooms, hours: weekdays);

  BoardController look(BoardPeriod period, {BoardForm form = BoardForm.times, Day? day}) =>
      BoardController(anchor: day ?? tuesday, period: period, form: form);

  testWidgets('today it begins a little before now, with no hour cut in two', (tester) async {
    for (final (hour, minute, hidden, first) in const [
      (10, 0, '08:00', '09:00'),
      (10, 14, '08:00', '09:00'),
      (10, 15, '09:00', '10:00'),
      (10, 59, '09:00', '10:00'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await pumpBoard(
        tester,
        board(look(BoardPeriod.week)),
        size: const Size(1280, 500),
        clock: at(tuesday, hour, minute),
      );
      final top = tester.getBottomLeft(find.ancestor(of: find.text('Tue'), matching: find.byType(InkWell)).first).dy;
      expect(tester.getTopLeft(find.text(first)).dy, greaterThanOrEqualTo(top), reason: '$hour:$minute');
      expect(tester.getBottomLeft(find.text(hidden)).dy, lessThanOrEqualTo(top), reason: '$hour:$minute');
    }
  });

  testWidgets('in the evening it opens at the end of the day and stays there', (tester) async {
    await pumpBoard(tester, board(look(BoardPeriod.week)), size: const Size(1280, 600), clock: at(tuesday, 20));
    final down = _scroll(tester, Axis.vertical);
    expect(down.pixels, down.maxScrollExtent);
    expect(down.isScrollingNotifier.value, isFalse);
  });

  testWidgets('of more days than there is room for, the one looked at is in sight', (tester) async {
    const rooms = [BoardResource(id: 'a', title: 'A1')];
    for (final (period, form, size) in const [
      (BoardPeriod.week, BoardForm.times, Size(390, 800)),
      (BoardPeriod.week, BoardForm.resources, Size(390, 800)),
      (BoardPeriod.month, BoardForm.resources, Size(1280, 800)),
    ]) {
      await pumpBoard(
        tester,
        board(
          look(period, form: form, day: Day.of(2026, 2, 27)),
          rooms: rooms,
        ),
        size: size,
      );
      final day = tester.getRect(find.text('27'));
      expect(day.left >= 0 && day.right <= size.width, isTrue, reason: '${period.name} as ${form.name}: $day');
    }
  });

  testWidgets('a week has room beside a panel, and the names of the rooms leave the hours what they do not need', (
    tester,
  ) async {
    const rooms = [BoardResource(id: 'a', title: 'A1'), BoardResource(id: 'b', title: 'Room')];
    await pumpBoard(
      tester,
      board(look(BoardPeriod.week, form: BoardForm.resources), rooms: rooms),
      size: const Size(672, 600),
    );
    expect(_scroll(tester, Axis.horizontal).maxScrollExtent, 0);

    double hoursFrom() => tester.getTopLeft(find.text('08:00')).dx;
    await pumpBoard(
      tester,
      board(
        look(BoardPeriod.day, form: BoardForm.resources, day: tuesday + 1),
        rooms: rooms,
      ),
      size: const Size(390, 600),
    );
    expect(hoursFrom(), lessThan(90));
    await pumpBoard(
      tester,
      board(
        look(BoardPeriod.day, form: BoardForm.resources, day: tuesday + 1),
        rooms: const [BoardResource(id: 'a', title: 'The large room under the roof')],
      ),
      size: const Size(390, 600),
    );
    expect(hoursFrom(), lessThan(390 * 0.4 + 8), reason: 'and a long name leaves them the larger part');
  });

  testWidgets('after a pointer a longer view begins at its top, after a key it shows where the keyboard is', (
    tester,
  ) async {
    final rooms = [for (var i = 0; i < 30; i++) BoardResource(id: '$i', title: 'Room $i')];
    final controller = look(BoardPeriod.week, form: BoardForm.resources);
    await pumpBoard(
      tester,
      board(
        controller,
        rooms: rooms,
        items: [item('Yoga', place(tuesday, 600, 660, on: '25'))],
      ),
    );
    await tester.tapAt(const Offset(700, 200), kind: PointerDeviceKind.mouse);
    controller.period = BoardPeriod.month;
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'board');
    expect(_scroll(tester, Axis.vertical).pixels, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
    await tester.pumpAndSettle();
    expect(controller.period, BoardPeriod.week);
    expect(_scroll(tester, Axis.vertical).pixels, greaterThan(0));
    expect(tester.getRect(_tile('Yoga')).bottom, lessThanOrEqualTo(800));
  });

  testWidgets('two lines hold a title and its time; what only happens keeps its title', (tester) async {
    const long = 'Cleaning or maintenance of the whole room';
    await pumpBoard(
      tester,
      board(
        look(BoardPeriod.week, form: BoardForm.resources),
        rooms: const [BoardResource(id: 'a', title: 'A1')],
        items: [
          item('booked', place(tuesday, 600, 660, on: 'a'), title: long),
          item('told', place(tuesday + 1, 600, 600, on: 'a'), title: long),
        ],
      ),
      theme: ThemeData(extensions: const [BoardLook(barExtent: 42)]),
    );
    expect(find.descendant(of: _tile('booked'), matching: find.text('10:00')), findsOneWidget);
    expect(find.descendant(of: _tile('told'), matching: find.text('10:00')), findsNothing);
  });

  testWidgets('an hour stands on one line, however long the clock of the reader writes it', (tester) async {
    await pumpBoard(
      tester,
      BoardScope(
        now: () => now,
        words: (context) => _TwiceTwelve(MaterialLocalizations.of(context)),
        child: board(look(BoardPeriod.day), items: [item('early', place(tuesday, 600, 660))]),
      ),
    );
    final hour = tester.getRect(find.text('10:00 AM'));
    expect(hour.height, lessThan(20), reason: 'one line of small letters');
    expect(hour.right, lessThan(tester.getRect(_tile('early')).left), reason: 'and beside the days');
  });

  testWidgets('a low item says its detail beside its time, where there is room for it', (tester) async {
    final short = item('short', place(tuesday, 600, 645), title: 'Pilates', detail: 'Dalia, Studio A');
    await pumpBoard(tester, board(look(BoardPeriod.day), items: [short]));
    expect(find.text('10:00–10:45, Dalia, Studio A'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await pumpBoard(tester, board(look(BoardPeriod.week), items: [short]));
    expect(find.text('10:00–10:45'), findsOneWidget);
    expect(find.textContaining('Dalia'), findsNothing, reason: 'not its first letters');
  });

  group('what begins above the view', () {
    Finder words(String id) => find.descendant(of: _tile(id), matching: find.byType(RichText));

    testWidgets('keeps its name in sight while its hours go by, and ends with it', (tester) async {
      await pumpBoard(
        tester,
        board(look(BoardPeriod.day), items: [item('desk', place(tuesday, 480, 1080), title: 'Desk 4')]),
        size: const Size(390, 700),
      );
      final down = _scroll(tester, Axis.vertical);
      final view = tester.getRect(find.byType(SingleChildScrollView).first);
      expect(tester.getRect(_tile('desk')).top, lessThan(view.top), reason: 'it began before the hours in sight');
      expect(tester.getRect(words('desk')).top, inInclusiveRange(view.top, view.top + 8));
      down.jumpTo(down.pixels + 120);
      await tester.pump();
      expect(tester.getRect(words('desk')).top, inInclusiveRange(view.top, view.top + 8));
      down.jumpTo(down.maxScrollExtent);
      await tester.pump();
      expect(tester.getRect(words('desk')).bottom, lessThanOrEqualTo(tester.getRect(_tile('desk')).bottom));
    });

    for (final direction in TextDirection.values) {
      testWidgets('the same across, ${direction.name}', (tester) async {
        await pumpBoard(
          tester,
          board(
            look(BoardPeriod.day, form: BoardForm.resources),
            rooms: [
              for (final id in const ['a', 'b', 'c']) BoardResource(id: id, title: 'Room $id'),
            ],
            items: [item('desk', place(tuesday, 480, 1080, on: 'a'), title: 'Desk 4')],
          ),
          size: const Size(390, 700),
          direction: direction,
        );
        // the strip of days above the board can be swiped, too
        final hours = find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(Scrollable));
        final across = tester.stateList<ScrollableState>(hours).last.position,
            names = tester.getRect(find.text('Room a'));
        across.jumpTo(across.pixels + 100);
        await tester.pump();
        expect(tester.getRect(_tile('desk')).overlaps(names), isTrue, reason: 'it began under the names');
        final name = tester.getRect(words('desk').first);
        expect(name.overlaps(names), isFalse, reason: '$name beside $names');
        expect(name.left >= 0 && name.right <= 390, isTrue, reason: '$name');
      });
    }
  });

  group('a day of which nobody says when it begins', () {
    ScheduleBoard<String> open(BoardController controller, List<BoardItem<String>> items) => ScheduleBoard<String>(
      controller: controller,
      items: items,
      options: const BoardOptions(shown: (from: 0, to: 24 * 60)),
    );

    double hour(WidgetTester tester, double hour) =>
        _scroll(tester, Axis.vertical).pixels - hour * const BoardLook().hourExtent;

    testWidgets('begins in the morning, or with an item before that, also when that is read later', (tester) async {
      final controller = look(BoardPeriod.day, day: tuesday + 1);
      await pumpBoard(tester, open(controller, const []), size: const Size(390, 700));
      expect(hour(tester, 7.5), 0);
      final early = [item('train', place(tuesday + 1, 6 * 60, 7 * 60))];
      await pumpBoard(tester, open(controller, early), size: const Size(390, 700));
      await tester.pump();
      expect(hour(tester, 5.5), 0);
    });

    testWidgets('and never moves again once someone scrolled', (tester) async {
      final controller = look(BoardPeriod.day, day: tuesday + 1);
      await pumpBoard(tester, open(controller, const []), size: const Size(390, 700));
      _scroll(tester, Axis.vertical).jumpTo(9 * const BoardLook().hourExtent);
      final early = [item('train', place(tuesday + 1, 6 * 60, 7 * 60))];
      await pumpBoard(tester, open(controller, early), size: const Size(390, 700));
      await tester.pump();
      expect(hour(tester, 9), 0);
    });
  });

  testWidgets('the time in sight stays when hours before it come into the board', (tester) async {
    final controller = look(BoardPeriod.day);
    Widget hours(List<BoardItem<String>> items) => ScheduleBoard<String>(
      controller: controller,
      items: items,
      hours: weekdays,
      options: const BoardOptions(shown: (from: 8 * 60, to: 20 * 60)),
    );
    await pumpBoard(tester, hours(const []), size: const Size(390, 500));
    _scroll(tester, Axis.vertical).jumpTo(200);
    await tester.pump();
    final before = tester.getTopLeft(find.text('14:00'));
    await pumpBoard(tester, hours([item('early', place(tuesday, 6 * 60, 7 * 60))]), size: const Size(390, 500));
    await tester.pump();
    expect(tester.getTopLeft(find.text('14:00')), before);
  });

  testWidgets('"All day" stands beside what lasts whole days, not beside what only happens', (tester) async {
    final alert = item('alert', place(tuesday, 600, 600));
    await pumpBoard(tester, board(look(BoardPeriod.day), items: [alert]));
    expect(find.text('All day'), findsNothing);
    final fair = item('fair', Placement(start: at(tuesday, 0), end: at(tuesday + 1, 0), allDay: true));
    await pumpBoard(tester, board(look(BoardPeriod.day), items: [alert, fair]));
    expect(find.text('All day'), findsOneWidget);
  });

  testWidgets('nobody scrolls for a few pixels: days that nearly have room share what there is', (tester) async {
    const rooms = [BoardResource(id: 'a', title: 'A1')];
    for (final form in const [BoardForm.times, BoardForm.resources]) {
      for (final (width, scrolls) in const [(590.0, false), (520.0, true)]) {
        await pumpBoard(
          tester,
          board(look(BoardPeriod.week, form: form), rooms: rooms),
          size: Size(width, 800),
        );
        expect(_scroll(tester, Axis.horizontal).maxScrollExtent > 0, scrolls, reason: '${form.name} on $width px');
      }
    }
  });

  testWidgets('no word is cut in two', (tester) async {
    await pumpBoard(
      tester,
      board(
        look(BoardPeriod.week),
        items: [
          for (final id in const ['a', 'b', 'c'])
            item(id, place(tuesday, 600, 960), title: 'Booking', detail: 'Cooperative workspaces'),
          item('alone', place(tuesday + 1, 600, 960), title: 'Yoga', detail: 'on the roof'),
        ],
      ),
      size: const Size(1100, 800),
    );
    RenderParagraph words(String id) =>
        tester.renderObject(find.descendant(of: _tile(id), matching: find.byType(RichText)).first);
    expect(words('a').softWrap, isFalse, reason: 'its lines end at the edge');
    expect(words('alone').softWrap, isTrue);
    // nor is a time
    await pumpBoard(
      tester,
      board(
        look(BoardPeriod.week),
        items: [
          for (final id in const ['a', 'b', 'c', 'd']) item(id, place(tuesday, 600, 960), title: id),
        ],
      ),
      size: const Size(1100, 800),
    );
    expect(words('a').softWrap, isFalse);
  });

  testWidgets('the item whose details the host shows is marked, for eyes and ears', (tester) async {
    final semantics = tester.ensureSemantics(), controller = look(BoardPeriod.week);
    final marks = find.byWidgetPredicate(
      (widget) => switch (widget) {
        DecoratedBox(decoration: ShapeDecoration(shape: RoundedRectangleBorder(:final side))) => side.width == 2,
        _ => false,
      },
    );
    await pumpBoard(tester, board(controller, items: [item('Yoga', place(tuesday, 600, 660))]));
    expect(marks, findsNothing);
    controller.selected = 'Yoga';
    await tester.pumpAndSettle();
    expect(tester.getRect(marks), tester.getRect(_tile('Yoga')));
    expect(tester.getSemantics(find.bySemanticsLabel(RegExp('^Yoga,'))), isSemantics(isSelected: true));
    semantics.dispose();
  });
}
