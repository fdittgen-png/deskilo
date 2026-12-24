// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stays while a board changes under a person: the frame while its items are still on their way, and the keyboard while
// other days or another form come.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import 'support.dart';

const _rooms = [
  BoardResource(id: 'a', title: 'Studio A'),
  BoardResource(id: 'b', title: 'Studio B'),
  BoardResource(id: 'c', title: 'Studio C'),
];
const _words = BoardWords(DefaultMaterialLocalizations());

/// The items of a host, which arrive when they are read.
class _Items extends ValueNotifier<List<BoardItem<String>>?> {
  _Items() : super(null);

  final opened = <String>[];

  Widget board(BoardController controller, {bool rooms = false, BoardEditing<String>? editing}) =>
      ValueListenableBuilder(
        valueListenable: this,
        builder: (context, items, _) => ScheduleBoard<String>(
          controller: controller,
          items: items ?? const [],
          complete: items != null,
          resources: rooms && items != null ? _rooms : const [],
          hours: weekdays,
          editing: editing,
          onOpen: (item) => opened.add(item.id),
        ),
      );
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

/// Tab until the keyboard is on the board.
Future<void> _toBoard(WidgetTester tester) async {
  for (var i = 0; i < 12 && FocusManager.instance.primaryFocus?.debugLabel != 'board'; i++) {
    await _press(tester, LogicalKeyboardKey.tab);
  }
}

void main() {
  final yoga = item('Yoga', place(tuesday, 600, 660, on: 'a'));
  final pilates = item('Pilates', place(tuesday + 1, 720, 765, on: 'b'));

  for (final (name, period, form, size) in const [
    ('a week', BoardPeriod.week, BoardForm.times, Size(1280, 800)),
    ('a day on a phone', BoardPeriod.day, BoardForm.times, Size(390, 700)),
    ('a month', BoardPeriod.month, BoardForm.times, Size(1280, 800)),
    ('the rooms of a week', BoardPeriod.week, BoardForm.resources, Size(1280, 800)),
    ('the rooms of a day', BoardPeriod.day, BoardForm.resources, Size(320, 800)),
  ]) {
    testWidgets('$name stands before its items are read, calls nothing empty, and does not move when they come', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics(), host = _Items();
      final controller = BoardController(anchor: tuesday, period: period, form: form);
      await pumpBoard(tester, host.board(controller, rooms: form == BoardForm.resources), size: size);
      final day = find.text(period == BoardPeriod.day && form == BoardForm.resources ? '09:00' : '3').first;
      final before = tester.getTopLeft(day);
      expect(find.text(_words.nothing), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'(^|\D)0 entries')), findsNothing);
      host.value = [yoga, pilates];
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(day), before);
      expect(find.bySemanticsLabel(RegExp('^Yoga,')), findsWidgets);
      semantics.dispose();
    });
  }

  testWidgets('a list without an entry says so only once all is read, and an only entry is heard on its own', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics(), host = _Items();
    await pumpBoard(tester, host.board(BoardController(anchor: tuesday, form: BoardForm.list)));
    expect(find.text(_words.nothing), findsNothing);
    host.value = const [];
    await tester.pumpAndSettle();
    expect(find.text(_words.nothing), findsOneWidget);
    host.value = [yoga];
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('^Yoga,')),
      findsOneWidget,
      reason: 'not run together with the name of its day',
    );
    semantics.dispose();
  });

  testWidgets('the keyboard stays on the board while other days and another form come', (tester) async {
    final host = _Items()..value = [yoga, pilates];
    final controller = BoardController(anchor: tuesday);
    await pumpBoard(tester, host.board(controller));
    await _toBoard(tester);
    await _press(tester, LogicalKeyboardKey.pageDown);
    await _press(tester, LogicalKeyboardKey.pageDown);
    expect(controller.anchor, tuesday + 14, reason: 'the second key still finds the board');
    await _press(tester, LogicalKeyboardKey.pageUp);
    await _press(tester, LogicalKeyboardKey.pageUp);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(host.opened, ['Yoga'], reason: 'it is at an item again, not only near the board');

    await _press(tester, LogicalKeyboardKey.keyA);
    expect(controller.form, BoardForm.list);
    await _press(tester, LogicalKeyboardKey.tab);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(host.opened, ['Yoga', 'Yoga'], reason: 'from the list Tab goes to its first line');
    await _press(tester, LogicalKeyboardKey.keyA);
    expect(controller.form, BoardForm.times);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'board');
  });

  testWidgets('the keyboard stays where an item was put back, and where one was taken away', (tester) async {
    final host = _Items()..value = [yoga, item('Later', place(tuesday, 720, 780))];
    final editing = BoardEditing<String>(
      apply: (change) async {
        final goes = await showDialog<bool>(
          context: tester.element(find.byType(Scaffold)),
          builder: (dialog) => AlertDialog(
            actions: [
              for (final goes in const [true, false])
                TextButton(onPressed: () => Navigator.of(dialog).pop(goes), child: Text(goes ? 'Go' : 'Keep')),
            ],
          ),
        );
        if (!goes!) return const Declined();
        host.value = [...host.value!.where((item) => item.id != change.item!.id)];
        return Applied(undo: change.inverse);
      },
    );
    addTearDown(editing.dispose);
    await pumpBoard(tester, host.board(BoardController(anchor: tuesday), editing: editing));
    await _toBoard(tester);
    Future<void> answer(String word) async {
      await _press(tester, LogicalKeyboardKey.delete);
      await tester.tap(find.text(word));
      await tester.pumpAndSettle();
    }

    await answer('Keep');
    await _press(tester, LogicalKeyboardKey.enter);
    expect(host.opened, ['Yoga']);
    await answer('Go');
    await _press(tester, LogicalKeyboardKey.enter);
    expect(host.opened, ['Yoga']);
    expect(editing.session.inHand, isNotNull, reason: 'the time it had is free now, and Enter takes it');
  });

  for (final saidFirst in const [true, false]) {
    testWidgets('after a hand it is where the item was put, ${saidFirst ? 'after a question' : 'at once'}', (
      tester,
    ) async {
      final host = _Items()..value = [item('Early', place(tuesday, 540, 570)), yoga];
      final editing = BoardEditing<String>(
        apply: (change) async {
          if (saidFirst) {
            await showDialog<void>(
              context: tester.element(find.byType(Scaffold)),
              builder: (dialog) => TextButton(onPressed: Navigator.of(dialog).pop, child: const Text('Go')),
            );
          }
          // what comes back is another item, as a class that is changed for every week from now on
          host.value = [host.value!.first, item('Yoga II', change.after!)];
          return Applied(undo: change.inverse);
        },
      );
      addTearDown(editing.dispose);
      await pumpBoard(tester, host.board(BoardController(anchor: tuesday), editing: editing));
      await tester.tap(find.byKey(const ValueKey(('Early', true))));
      final hand = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey(('Yoga', true)))),
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 4; i++) {
        await hand.moveBy(const Offset(0, 56));
        await tester.pump();
      }
      await hand.up();
      await tester.pumpAndSettle();
      if (saidFirst) {
        await tester.tap(find.text('Go'));
        await tester.pumpAndSettle();
      } else {
        await _press(tester, LogicalKeyboardKey.tab);
        await _toBoard(tester);
      }
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'board');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(host.opened, ['Early', 'Yoga II']);
    });
  }

  for (final (name, form, count) in const [
    ('the strip above the hours, and the hours', BoardForm.times, 2),
    ('many rooms', BoardForm.resources, 1),
    ('a list', BoardForm.list, 3),
  ]) {
    testWidgets('Tab goes once through $name and on behind the board, wherever that is scrolled', (tester) async {
      final rooms = [for (var i = 0; i < 30; i++) BoardResource(id: '$i', title: 'Studio $i')];
      await pumpBoard(
        tester,
        Column(
          children: [
            TextButton(onPressed: () {}, child: const Text('Before')),
            Expanded(
              child: ScheduleBoard<String>(
                controller: BoardController(anchor: tuesday, form: form),
                items: [
                  item('Fair', Placement(start: at(tuesday, 0), end: at(tuesday + 1, 0), resourceId: '20')),
                  item('Late', place(tuesday + 1, 1020, 1080, on: '25')),
                  item('Later', place(tuesday + 2, 1020, 1080, on: '29')),
                ],
                resources: form == BoardForm.resources ? rooms : const [],
                hours: weekdays,
                onOpen: (_) {},
              ),
            ),
            TextButton(onPressed: () {}, child: const Text('Behind')),
          ],
        ),
        size: const Size(1280, 420),
      );
      final stops = <FocusNode>[];
      for (var i = 0; i < 12; i++) {
        await _press(tester, LogicalKeyboardKey.tab);
        final here = FocusManager.instance.primaryFocus!;
        if (here == stops.firstOrNull) break;
        expect(stops, isNot(contains(here)), reason: 'nobody goes in a circle on the board');
        stops.add(here);
      }
      expect(stops, hasLength(2 + count));
    });
  }

  testWidgets('D opens the day the keyboard is at', (tester) async {
    final host = _Items()..value = [pilates];
    final controller = BoardController(anchor: tuesday);
    await pumpBoard(tester, host.board(controller));
    await _toBoard(tester);
    await _press(tester, LogicalKeyboardKey.keyD);
    expect((controller.period, controller.anchor), (BoardPeriod.day, tuesday + 1));
    await _press(tester, LogicalKeyboardKey.enter);
    expect(host.opened, ['Pilates']);
  });

  testWidgets('past the last item of a day an arrow goes on to the next day, and up and down never leave the board', (
    tester,
  ) async {
    final host = _Items()..value = [yoga, pilates];
    final controller = BoardController(anchor: tuesday, period: BoardPeriod.day);
    await pumpBoard(tester, host.board(controller));
    await _toBoard(tester);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'board');
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(controller.anchor, tuesday + 1);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(host.opened, ['Pilates']);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(controller.anchor, tuesday);
  });
}
