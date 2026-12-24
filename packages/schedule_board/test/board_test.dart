// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a mouse, a finger and the keyboard do on a board: an item is opened, carried, made longer or drawn anew, a rule
// that blocks it says why while it is held, and Undo brings it back. A screen reader hears and does the same.
import 'dart:async';
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import 'support.dart';

const rooms = [BoardResource(id: 'a', title: 'Studio A'), BoardResource(id: 'b', title: 'Studio B')];

/// The words of a week that stands for every week.
class _Weekdays extends BoardWords {
  const _Weekdays(super.dates);

  static const _names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  @override
  String day(Day day) => _names[day.weekday - 1];

  @override
  String weekday(Day day, {bool narrow = false}) => this.day(day).substring(0, narrow ? 1 : 3);

  @override
  String dayNumber(Day day) => '';
}

/// A board with its host: what was sent, and the items as the host has them.
class _Host {
  _Host(this.items, {this.answer, this.rules = const [withinRights, withinOpenHours, oneAtATime]});

  List<BoardItem<String>> items;
  final FutureOr<ChangeResult<String>> Function(BoardChange<String> change)? answer;
  final List<BoardRule<String>> rules;
  final sent = <BoardChange<String>>[];
  final opened = <String>[];

  late final editing = BoardEditing<String>(
    apply: (change) async {
      sent.add(change);
      return await answer?.call(change) ?? Applied(undo: change.inverse);
    },
    rules: rules,
  );

  Placement? get after => sent.lastOrNull?.after;

  Widget board(
    BoardController controller, {
    bool editable = true,
    List<BoardResource> resources = const [],
    Widget? Function(BuildContext, BoardItem<String>)? action,
    BoardOptions options = const BoardOptions(),
    IconData? Function(BoardItem<String>)? sign,
  }) => ScheduleBoard<String>(
    controller: controller,
    items: items,
    resources: resources,
    options: options,
    hours: weekdays,
    editing: editable ? editing : null,
    onOpen: (item) => opened.add(item.id),
    action: action,
    sign: sign,
  );
}

BoardController _look(BoardPeriod period, [BoardForm form = BoardForm.times]) =>
    BoardController(anchor: tuesday, period: period, form: form);

/// The item named [title], where it is drawn.
Finder _shown(String title) => find.bySemanticsLabel(RegExp('^$title,'));

/// The middle of the item named [title].
Offset _center(WidgetTester tester, String title) => tester.getCenter(_shown(title));

/// One hour down in a week of 1280 by 800.
Future<double> _hour(WidgetTester tester) async =>
    tester.getTopLeft(find.text('11:00')).dy - tester.getTopLeft(find.text('10:00')).dy;

Future<void> _drag(
  WidgetTester tester,
  Offset from,
  Offset by, {
  PointerDeviceKind kind = PointerDeviceKind.mouse,
  bool press = false,
}) async {
  final gesture = await tester.startGesture(from, kind: kind);
  await tester.pump(press ? const Duration(milliseconds: 600) : const Duration(milliseconds: 20));
  await gesture.moveBy(by / 2);
  await tester.pump();
  await gesture.moveBy(by / 2);
  await tester.pump();
  await gesture.up();
  await _settle(tester);
}

/// Until nothing moves any more; a board at rest asks for no frames.
Future<void> _settle(WidgetTester tester) =>
    tester.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));

void main() {
  final yoga = item('Yoga', place(tuesday, 600, 660));

  testWidgets('a mouse carries an item to another day and hour, and Undo brings it back', (tester) async {
    final host = _Host([yoga]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week)));
    final day = tester.getTopLeft(find.text('Wed')).dx - tester.getTopLeft(find.text('Tue')).dx;
    await _drag(tester, _center(tester, 'Yoga'), Offset(day, 2 * await _hour(tester)));
    expect(host.after, place(tuesday + 1, 720, 780));
    expect(find.textContaining('Wed, Feb 4, 12:00–13:00'), findsOneWidget, reason: 'the notice says where it is now');
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(host.after, yoga.placement);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('where a person wants less motion everything stands at once, the notice too', (tester) async {
    final host = _Host([yoga]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week)), still: true);
    await _drag(tester, _center(tester, 'Yoga'), Offset(0, 2 * await _hour(tester)));
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(find.text('Undo'), findsNothing);
    expect(host.after, yoga.placement);
  });

  testWidgets('a hand that drifts a little does not change the room', (tester) async {
    final host = _Host([item('Yoga', place(tuesday, 600, 660, on: 'b'))]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.day, BoardForm.resources), resources: rooms));
    await _drag(tester, _center(tester, 'Yoga'), Offset(-6, await _hour(tester)));
    expect(host.after, place(tuesday, 660, 720, on: 'b'));
  });

  testWidgets('free time is drawn with a mouse, or taken with a click', (tester) async {
    final host = _Host([yoga]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week)));
    final hour = await _hour(tester), under = _center(tester, 'Yoga') + Offset(0, hour * 1.5);
    await _drag(tester, under, Offset(0, hour));
    expect((host.sent.last.kind, host.after), (ChangeKind.create, place(tuesday, 720, 780)));
    await tester.tapAt(under, kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(host.after, place(tuesday, 720, 780));
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('the end of an item is pulled to make it longer', (tester) async {
    final host = _Host([yoga]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week)));
    final tile = tester.getRect(find.bySemanticsLabel(RegExp('^Yoga')));
    await _drag(tester, tile.bottomCenter - const Offset(0, 2), Offset(0, await _hour(tester) / 2));
    expect(host.after, place(tuesday, 600, 690));
  });

  testWidgets('a finger scrolls over an item, and carries it after a long press', (tester) async {
    final host = _Host([yoga]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.day)), size: const Size(390, 700));
    final hour = await _hour(tester);
    await _drag(tester, _center(tester, 'Yoga'), Offset(0, -hour), kind: PointerDeviceKind.touch);
    expect(host.sent, isEmpty);
    await _drag(tester, _center(tester, 'Yoga'), Offset(0, hour), kind: PointerDeviceKind.touch, press: true);
    expect(host.after, place(tuesday, 660, 720));
  });

  testWidgets('the keyboard opens, carries, lengthens, puts back and takes free time', (tester) async {
    final host = _Host([yoga]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week)));
    Future<void> press(LogicalKeyboardKey key, {bool shift = false}) async {
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
    }

    // after the headings the board is one Tab stop, and begins at the first item that is not over
    for (var i = 0; i < 9 && FocusManager.instance.primaryFocus?.debugLabel != 'board'; i++) {
      await press(LogicalKeyboardKey.tab);
    }
    await press(LogicalKeyboardKey.enter);
    expect(host.opened, ['Yoga']);

    await press(LogicalKeyboardKey.space);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown, shift: true);
    await press(LogicalKeyboardKey.enter);
    expect(host.after, place(tuesday + 1, 615, 690));

    host.sent.clear();
    await press(LogicalKeyboardKey.space);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.escape);
    expect(host.sent, isEmpty);

    // the next stop down from the item is the free time after it
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    expect(host.sent.single.kind, ChangeKind.create);
    expect(host.after, place(tuesday + 1, 705, 765), reason: 'free from 11:30, and one step down');
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a screen reader is where the keyboard is, and the keyboard where a screen reader goes', (tester) async {
    final semantics = tester.ensureSemantics();
    final host = _Host([yoga]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week)));
    List<String> focused() => [
      for (final node
          in find.semantics.byPredicate((node) => node.flagsCollection.isFocused == Tristate.isTrue).evaluate())
        node.label,
    ];
    for (var i = 0; i < 9 && FocusManager.instance.primaryFocus?.debugLabel != 'board'; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focused(), ['Yoga, Tue, Feb 3, 10:00–11:00'], reason: 'the item, and not the board around it');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(focused(), ['Free, Tue, Feb 3, 11:00–18:00']);

    tester.semantics.performAction(find.semantics.byLabel(RegExp('^Yoga')), SemanticsAction.focus);
    await tester.pump();
    expect(focused(), ['Yoga, Tue, Feb 3, 10:00–11:00']);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(host.opened, ['Yoga'], reason: 'the keyboard went there too');
    semantics.dispose();
  });

  testWidgets('in a month the day the keyboard is at is told with what stands on it', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpBoard(tester, _Host([yoga]).board(_look(BoardPeriod.month)));
    for (var i = 0; i < 9 && FocusManager.instance.primaryFocus?.debugLabel != 'board'; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    final here = find.semantics.byPredicate((node) => node.flagsCollection.isFocused == Tristate.isTrue);
    expect(here.evaluate().single.label, 'Wed, Feb 4, 0 entries');
    semantics.dispose();
  });

  testWidgets('what was opened has the keyboard again once it is closed, and the hours stay where they were', (
    tester,
  ) async {
    final late = item('Late', place(tuesday, 1020, 1080));
    await pumpBoard(
      tester,
      Builder(
        builder: (context) => ScheduleBoard<String>(
          controller: _look(BoardPeriod.week),
          items: [yoga, late],
          hours: weekdays,
          onOpen: (_) =>
              Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Opened')))),
        ),
      ),
      size: const Size(1280, 400),
    );
    final entry = find.bySemanticsLabel(RegExp('^Late,'));
    double hours() => Scrollable.of(tester.element(entry), axis: Axis.vertical).position.pixels;
    // the item stands at the lower edge, where a margin around it would move the hours
    await Scrollable.ensureVisible(tester.element(entry), alignment: 1);
    await _settle(tester);
    final before = hours();
    await tester.tap(entry);
    await _settle(tester);
    expect(find.text('Opened'), findsOneWidget);
    Navigator.of(tester.element(find.text('Opened'))).pop();
    await _settle(tester);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'board');
    expect(hours(), moreOrLessEquals(before));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(find.text('Opened'), findsOneWidget, reason: 'the keyboard is at the item that was opened');
  });

  testWidgets('a day says as much of its name as its column has room for', (tester) async {
    Future<void> show(double textScale) => pumpBoard(
      tester,
      ScheduleBoard<String>(controller: _look(BoardPeriod.week), items: const [], hours: weekdays),
      size: const Size(640, 700),
      textScale: textScale,
      theme: ThemeData(extensions: const [BoardLook(minColumn: 40)]),
    );
    // seven columns share the width; a letter of a test is as wide as it is high
    await show(1);
    expect(find.text('Tue'), findsOneWidget);
    await show(1.5);
    expect(find.text('Tue'), findsNothing);
    expect(find.text('T'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a screen reader hears an item whole, moves it and finds free time', (tester) async {
    final semantics = tester.ensureSemantics();
    final host = _Host([
      item(
        'Yoga',
        place(tuesday, 600, 660, on: 'a'),
        detail: 'Mila, 9 of 12',
        status: ItemStatus.waiting,
      ),
    ]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week), resources: rooms));
    final spoken = find.bySemanticsLabel(
      'Yoga, Tue, Feb 3, 10:00–11:00, Studio A, Mila, 9 of 12, Waiting for a decision',
    );
    expect(spoken, findsOneWidget);
    tester.semantics.customAction(
      find.semantics.byLabel(RegExp('^Yoga')),
      const CustomSemanticsAction(label: 'Move later'),
    );
    await tester.pump();
    expect(host.after, place(tuesday, 615, 675, on: 'a'));
    tester.semantics.tap(find.semantics.byLabel(RegExp('^Free, Wed')));
    await tester.pump();
    expect(host.sent.last.kind, ChangeKind.create);
    await tester.pump(const Duration(seconds: 8));
    semantics.dispose();
  });

  testWidgets('how an item stands is said in the host\'s words where it has better ones', (tester) async {
    final controller = _look(BoardPeriod.week);
    final host = _Host([
      item('Yoga', place(tuesday, 600, 660), status: ItemStatus.waiting, statusWords: 'On the waiting list'),
      item('Barre', place(tuesday, 700, 760), status: ItemStatus.waiting),
      item('Dance', place(tuesday, 800, 860), statusWords: 'never said of one that simply stands'),
    ]);
    await pumpBoard(tester, host.board(controller));
    expect(find.bySemanticsLabel('Yoga, Tue, Feb 3, 10:00–11:00, On the waiting list'), findsOneWidget);
    expect(find.bySemanticsLabel('Barre, Tue, Feb 3, 11:40–12:40, Waiting for a decision'), findsOneWidget);
    expect(find.bySemanticsLabel('Dance, Tue, Feb 3, 13:20–14:20'), findsOneWidget);
    controller.form = BoardForm.list;
    await _settle(tester);
    expect(find.text('On the waiting list'), findsOneWidget);
    expect(find.text('Waiting for a decision'), findsOneWidget);
    expect(find.textContaining('never said'), findsNothing);
  });

  testWidgets('a refusal says why and offers the nearest place', (tester) async {
    final host = _Host(
      [yoga],
      answer: (change) => change.after == place(tuesday, 720, 780)
          ? const Applied()
          : Refused(words: 'Mila teaches in Studio B then', instead: place(tuesday, 720, 780)),
    );
    await pumpBoard(tester, host.board(_look(BoardPeriod.week)));
    await _drag(tester, _center(tester, 'Yoga'), Offset(0, await _hour(tester)));
    expect(find.text('Mila teaches in Studio B then'), findsOneWidget);
    await tester.tap(find.text('Tue, Feb 3, 12:00–13:00'));
    await tester.pump();
    expect(host.after, place(tuesday, 720, 780));
    expect(find.text('Mila teaches in Studio B then'), findsNothing);
  });

  testWidgets('what cannot be is said while it is held, and never sent', (tester) async {
    final host = _Host([yoga, item('Pilates', place(tuesday, 720, 780))], rules: [withinOpenHours]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week)));
    final gesture = await tester.startGesture(_center(tester, 'Yoga'), kind: PointerDeviceKind.mouse);
    final sunday = tester.getCenter(find.text('Sun')).dx - tester.getCenter(find.text('Tue')).dx;
    await gesture.moveBy(Offset(sunday, 0));
    await tester.pump();
    expect(find.text('Closed at this time'), findsOneWidget);
    await gesture.up();
    await tester.pump();
    expect(host.sent, isEmpty);
  });

  testWidgets('in a month an item goes to another day and keeps its hour; more than fit are counted', (tester) async {
    final controller = _look(BoardPeriod.month);
    final host = _Host([
      yoga,
      for (var i = 0; i < 6; i++) item('Class $i', place(tuesday, 700 + i * 10, 710 + i * 10)),
    ], rules: const []);
    await pumpBoard(tester, host.board(controller));
    final day = tester.getCenter(find.text('Wed')).dx - tester.getCenter(find.text('Tue')).dx;
    await _drag(tester, _center(tester, 'Yoga'), Offset(day, 0));
    expect(host.after, place(tuesday + 1, 600, 660));
    await tester.tap(find.textContaining(RegExp(r'^\+\d')).first);
    await tester.pump();
    expect((controller.period, controller.anchor), (BoardPeriod.day, tuesday));
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a month with room for one line shows an item of each day, and beside the number how many more', (
    tester,
  ) async {
    final host = _Host([
      yoga,
      item('Pilates', place(tuesday, 700, 760)),
      item('Barre', place(tuesday, 800, 860)),
      item('Dance', place(tuesday + 1, 600, 660)),
    ]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.month)), size: const Size(1280, 380));
    expect(_shown('Yoga'), findsOneWidget);
    expect(_shown('Dance'), findsOneWidget);
    expect(_shown('Pilates'), findsNothing);
    expect(tester.getCenter(find.text('+2')).dy, closeTo(tester.getCenter(find.text('3')).dy, 2));
    expect(find.textContaining(RegExp(r'^\+')), findsOneWidget);
  });

  group('a day closed for a reason says so', () {
    final wednesday = tuesday + 1;
    final hours = OpenHours(weekdays.byWeekday, closures: {wednesday: 'Holiday', tuesday + 2: ''});
    Future<BoardController> show(WidgetTester tester, BoardPeriod period, BoardForm form, {Size? size}) async {
      final controller = BoardController(anchor: wednesday, period: period, form: form);
      final board = ScheduleBoard<String>(
        controller: controller,
        items: const [],
        resources: const [BoardResource(id: 'hall', title: 'Hall')],
        hours: hours,
      );
      await pumpBoard(tester, board, size: size ?? const Size(1280, 800));
      return controller;
    }

    for (final form in const [BoardForm.times, BoardForm.resources]) {
      testWidgets('above its column, as ${form.name}', (tester) async {
        await show(tester, BoardPeriod.week, form);
        expect(find.text('Holiday'), findsOneWidget);
        expect(find.text('Closed'), findsOneWidget, reason: 'Thursday is closed without a reason, Sunday always is');
        expect(find.bySemanticsLabel('Wed, Feb 4, Closed: Holiday'), findsOneWidget);
        expect(find.bySemanticsLabel('Sun, Feb 8, Closed'), findsOneWidget);
        expect(find.bySemanticsLabel('Fri, Feb 6'), findsOneWidget);
      });

      for (final size in const [Size(1280, 800), Size(390, 844)]) {
        testWidgets('above the day alone, as ${form.name} at ${size.width}', (tester) async {
          final controller = await show(tester, BoardPeriod.day, form, size: size);
          expect(find.text('Closed: Holiday'), findsOneWidget);
          controller.goTo(tuesday);
          await _settle(tester);
          expect(find.textContaining('Closed'), findsNothing);
        });
      }
    }

    testWidgets('in its place in the month, and in the list although nothing stands on it', (tester) async {
      final controller = await show(tester, BoardPeriod.month, BoardForm.times);
      expect(
        tester.renderObject<RenderParagraph>(find.text('Holiday')).didExceedMaxLines,
        isFalse,
        reason: 'read whole beside the number of its day',
      );
      expect(find.bySemanticsLabel(RegExp('^Wed, Feb 4, Closed: Holiday')), findsOneWidget);
      controller.show(BoardForm.list);
      await _settle(tester);
      expect(find.textContaining('Wed, Feb 4'), findsOneWidget);
      expect(find.textContaining('Closed: Holiday'), findsOneWidget);
      expect(find.textContaining('Fri, Feb 6'), findsNothing);
    });
  });

  testWidgets('what only happens at a moment stands above the hours with its time, and takes no room of others', (
    tester,
  ) async {
    final controller = _look(BoardPeriod.day);
    final host = _Host([
      item('Yoga', place(tuesday, 600, 660)),
      item('Message', place(tuesday, 610, 610)),
    ], rules: const []);
    await pumpBoard(tester, host.board(controller));
    final yoga = find.bySemanticsLabel('Yoga, Tue, Feb 3, 10:00–11:00'), alone = tester.getSize(yoga).width;
    expect(alone, greaterThan(1100), reason: 'as wide as without the message');
    final message = find.bySemanticsLabel('Message, Tue, Feb 3, 10:10');
    expect(tester.getBottomLeft(message).dy, lessThan(tester.getTopLeft(find.text('10:00')).dy));
    controller.form = BoardForm.list;
    await _settle(tester);
    expect(find.text('10:10'), findsOneWidget);
  });

  testWidgets('above the hours stand a few lines, and how many more there are; they lead to the list', (tester) async {
    final controller = _look(BoardPeriod.week);
    final host = _Host([for (var i = 0; i < 30; i++) item('Message $i', place(tuesday, 600 + i, 600 + i))]);
    await pumpBoard(tester, host.board(controller));
    expect(tester.getTopLeft(find.text('09:00')).dy, lessThan(400), reason: 'the hours keep most of the height');
    await tester.tap(find.textContaining(RegExp(r'^\+\d')));
    await _settle(tester);
    expect((controller.period, controller.form, controller.anchor), (BoardPeriod.day, BoardForm.list, tuesday));
    expect(find.text('Message 0'), findsOneWidget);
  });

  testWidgets('above the hours a day keeps its one line where another day has more than fit', (tester) async {
    Placement whole(Day day) => Placement(start: at(day, 0), end: at(day + 1, 0), allDay: true);
    final host = _Host([
      for (var i = 0; i < 4; i++) item('Fair $i', whole(tuesday)),
      item('Holiday', whole(tuesday + 2)),
    ]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week)), size: const Size(1280, 130));
    expect(_shown('Holiday'), findsOneWidget);
    expect(find.text('+4'), findsOneWidget);
    expect(find.bySemanticsLabel('Holiday, Thu, Feb 5, All day'), findsOneWidget);
  });

  for (final (name, period, form) in const [
    ('a month', BoardPeriod.month, BoardForm.times),
    ('the days of a room', BoardPeriod.week, BoardForm.resources),
    ('what stands above the hours', BoardPeriod.week, BoardForm.times),
  ]) {
    testWidgets('$name has bars as high as the host asks for a finger, and never lower than their text', (
      tester,
    ) async {
      Future<double> bar({double extent = 24, double textScale = 1}) async {
        await pumpBoard(
          tester,
          ScheduleBoard<String>(
            controller: _look(period, form),
            items: [item('Fair', Placement(start: at(tuesday, 0), end: at(tuesday + 2, 0), resourceId: 'a'))],
            resources: form == BoardForm.resources ? rooms : const [],
            hours: weekdays,
          ),
          textScale: textScale,
          theme: ThemeData(extensions: [BoardLook(barExtent: extent)]),
        );
        return tester.getSize(find.bySemanticsLabel(RegExp('^Fair,'))).height;
      }

      final semantics = tester.ensureSemantics();
      expect(await bar(), inInclusiveRange(22, 23));
      expect(await bar(extent: 50), 48);
      expect(await bar(textScale: 2), greaterThan(36));
      semantics.dispose();
    });
  }

  testWidgets('many rooms are rows: an item goes to another room or another hour', (tester) async {
    final host = _Host([item('Yoga', place(tuesday, 600, 720, on: 'r1'))]);
    await pumpBoard(
      tester,
      host.board(
        _look(BoardPeriod.day, BoardForm.resources),
        resources: [for (var i = 0; i < 40; i++) BoardResource(id: 'r$i', title: 'Desk $i', group: 'Floor ${i ~/ 20}')],
      ),
    );
    final row = tester.getCenter(find.text('Desk 2')).dy - tester.getCenter(find.text('Desk 1')).dy;
    await _drag(tester, _center(tester, 'Yoga'), Offset(0, row));
    expect(host.after, place(tuesday, 600, 720, on: 'r2'));
    expect(find.text('Desk 39'), findsNothing, reason: 'what is far out of sight is not built');
  });

  testWidgets('a board that is only read opens items and changes nothing', (tester) async {
    final host = _Host([yoga]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week), editable: false));
    await _drag(tester, _center(tester, 'Yoga'), const Offset(0, 80));
    await tester.tapAt(_center(tester, 'Yoga'));
    expect(host.sent, isEmpty);
    expect(host.opened, ['Yoga']);
  });

  testWidgets('where nothing new is made, free time is not offered and items still move', (tester) async {
    final host = _Host([yoga]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week), options: const BoardOptions(creates: false)));
    expect(find.bySemanticsLabel(RegExp('^Free,')), findsNothing);
    final hour = await _hour(tester);
    await _drag(tester, _center(tester, 'Yoga') + Offset(0, hour * 3), Offset(0, hour));
    expect(host.sent, isEmpty);
    await _drag(tester, _center(tester, 'Yoga'), Offset(0, hour));
    expect(host.after, place(tuesday, 660, 720));
  });

  testWidgets('the host\'s own sign stands on an item it knows more about', (tester) async {
    final host = _Host([yoga, item('Pilates', place(tuesday, 720, 780))]);
    await pumpBoard(
      tester,
      host.board(_look(BoardPeriod.week), sign: (item) => item.id == 'Yoga' ? Icons.verified_rounded : null),
    );
    Finder signOn(String id) =>
        find.descendant(of: find.byKey(ValueKey((id, true))), matching: find.byIcon(Icons.verified_rounded));
    expect(signOn('Yoga'), findsOneWidget);
    expect(signOn('Pilates'), findsNothing);
    double timeOf(String id) {
      final tile = find.byKey(ValueKey((id, true)));
      final time = find.descendant(of: tile, matching: find.textContaining(':00'));
      return tester.getTopLeft(time).dy - tester.getTopLeft(tile).dy;
    }

    expect(timeOf('Yoga'), timeOf('Pilates'), reason: 'a sign moves no line');
  });

  testWidgets('a closed weekday is left out until something stands on it', (tester) async {
    final host = _Host([yoga]);
    Widget board() => ScheduleBoard<String>(
      controller: _look(BoardPeriod.week),
      items: host.items,
      options: const BoardOptions(weekdays: {1, 2, 3, 4, 5}),
    );
    await pumpBoard(tester, board());
    expect(find.text('Sun'), findsNothing);
    host.items = [yoga, item('Open day', place(tuesday + 5, 600, 660))];
    await pumpBoard(tester, board());
    expect(find.text('Sun'), findsOneWidget);
    expect(find.text('Sat'), findsNothing);
  });

  group('a week that stands for every week', () {
    Widget board(_Host host, BoardController controller) => BoardScope(
      words: (context) => _Weekdays(MaterialLocalizations.of(context)),
      now: () => now,
      child: host.board(controller),
    );

    testWidgets('has weekdays without a date', (tester) async {
      final controller = BoardController.everyWeek(), monday = controller.weeks.first;
      final host = _Host([item('Yoga', place(monday + 1, 600, 660))]);
      await pumpBoard(tester, board(host, controller));
      expect(find.text('Tuesday'), findsOneWidget);
      expect(find.text('${(monday + 1).dayOfMonth}'), findsNothing);
      final day = tester.getCenter(find.text('Wednesday')).dx - tester.getCenter(find.text('Tuesday')).dx;
      await _drag(tester, _center(tester, 'Yoga'), Offset(day, 0));
      expect(host.after, place(monday + 2, 600, 660));
    });

    test('has no way out', () {
      final controller = BoardController.everyWeek(firstWeekday: DateTime.sunday), week = controller.weeks;
      controller.step(1);
      expect(controller.weeks.days, week.days);
      controller.goTo(tuesday);
      expect((controller.anchor.weekday, week.contains(controller.anchor)), (DateTime.tuesday, true));
      controller.period = BoardPeriod.month;
      expect(controller.period, BoardPeriod.week);
      controller
        ..goTo(week.last, period: BoardPeriod.day)
        ..step(1);
      expect(controller.anchor, week.first);
    });

    testWidgets('is a strip of weekdays on a phone', (tester) async {
      final controller = BoardController.everyWeek(period: BoardPeriod.day);
      Future<void> show(double textScale) =>
          pumpBoard(tester, board(_Host(const []), controller), size: const Size(390, 700), textScale: textScale);
      await show(1);
      await tester.tap(find.text('Wed'));
      expect(controller.anchor.weekday, DateTime.wednesday);
      await show(2);
      expect(find.text('Wed'), findsNothing, reason: 'as much of the name as there is room for');
      expect(find.text('W'), findsOneWidget);
    });
  });

  testWidgets('a line of the list carries its own button', (tester) async {
    final booked = <String>[];
    final host = _Host([yoga]);
    await pumpBoard(
      tester,
      host.board(
        _look(BoardPeriod.week, BoardForm.list),
        action: (_, item) => FilledButton(onPressed: () => booked.add(item.id), child: const Text('Book')),
      ),
      size: const Size(390, 700),
    );
    await tester.tap(find.text('Book'));
    expect(booked, ['Yoga']);
    expect(host.opened, isEmpty);
  });

  testWidgets('from right to left a day further is a step to the left', (tester) async {
    final host = _Host([yoga]);
    await pumpBoard(tester, host.board(_look(BoardPeriod.week)), direction: TextDirection.rtl);
    final day = tester.getCenter(find.text('Wed')).dx - tester.getCenter(find.text('Tue')).dx;
    expect(day, isNegative);
    await _drag(tester, _center(tester, 'Yoga'), Offset(day, 0));
    expect(host.after, place(tuesday + 1, 600, 660));
  });

  testWidgets('the wheel with Ctrl brings the hours closer', (tester) async {
    final controller = _look(BoardPeriod.week);
    await pumpBoard(tester, _Host([yoga]).board(controller));
    final before = await _hour(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    for (var i = 0; i < 5; i++) {
      await tester.sendEventToBinding(
        PointerScrollEvent(position: _center(tester, 'Yoga'), scrollDelta: const Offset(0, -40)),
      );
      await tester.pump();
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(controller.zoom, greaterThan(1.5));
    expect(await _hour(tester), greaterThan(before));
  });

  for (final period in BoardPeriod.values) {
    for (final form in BoardForm.values) {
      testWidgets('${period.name} as ${form.name} fits a small phone with large text', (tester) async {
        final host = _Host([
          yoga,
          item('Open day', Placement(start: at(tuesday, 0), end: at(tuesday + 2, 0), allDay: true)),
        ]);
        await pumpBoard(
          tester,
          Column(
            children: [
              BoardToolbar<String>(controller: _look(period, form), editing: host.editing),
              Expanded(child: host.board(_look(period, form), resources: rooms)),
            ],
          ),
          size: const Size(320, 568),
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
