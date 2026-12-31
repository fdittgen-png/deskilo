// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

/// Tuesday, half past nine.
final tuesday = Day.of(2026, 2, 3);
final now = const UtcZone().instantOf(tuesday, 9 * 60 + 30);

DateTime at(Day day, int hour, [int minute = 0]) => const UtcZone().instantOf(day, hour * 60 + minute);

Placement place(Day day, int from, int to, {String? on}) =>
    Placement(start: at(day, 0, from), end: at(day, 0, to), resourceId: on);

const every = {ItemAct.move, ItemAct.resize, ItemAct.reassign, ItemAct.remove};

BoardItem<String> item(
  String id,
  Placement placement, {
  String? title,
  String detail = '',
  ItemStatus status = ItemStatus.confirmed,
  String statusWords = '',
  Object? tone,
  Set<ItemAct> acts = every,
}) => BoardItem(
  id: id,
  title: title ?? id,
  placement: placement,
  data: id,
  detail: detail,
  status: status,
  statusWords: statusWords,
  tone: tone,
  acts: acts,
);

final weekdays = OpenHours.same(const [1, 2, 3, 4, 5], from: 8 * 60, to: 18 * 60);

Future<Day?> _chooseNone(BuildContext context, Day from) async => null;

/// A board in an app of [size], with its clock at [clock]; [pickDay] is null for a host that picks no day.
Future<void> pumpBoard(
  WidgetTester tester,
  Widget board, {
  Size size = const Size(1280, 800),
  double textScale = 1,
  TextDirection direction = TextDirection.ltr,
  ThemeData? theme,
  bool still = false,
  DateTime? clock,
  BoardWords Function(BuildContext context)? words,
  Future<Day?> Function(BuildContext context, Day from)? pickDay = _chooseNone,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale), disableAnimations: still),
        child: Directionality(
          textDirection: direction,
          child: BoardScope(
            words: words,
            now: () => clock ?? now,
            pickDay: pickDay,
            child: Scaffold(body: board),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}
