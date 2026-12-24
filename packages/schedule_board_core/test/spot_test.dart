// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a hand lets go names a day, a time and a resource by whole steps; what may not change stays, and an item keeps
// its hour over a change of the clock.
import 'package:schedule_board_core/schedule_board_core.dart';
import 'package:test/test.dart';

import 'paris.dart';

void main() {
  const zone = Paris();
  const math = PlacementMath(zone, BoardOptions(step: 15, newItemMinutes: 60));
  final tuesday = Day.of(2026, 2, 3);
  Placement at(Day day, int from, int to, {String? on = 'a'}) =>
      Placement(start: zone.instantOf(day, from), end: zone.instantOf(day, to), resourceId: on);
  Spot spot(Day day, int? minute, [String? on = 'a']) => (day: day, minute: minute, resourceId: on);

  test('an item follows the hand by steps, held where it was grabbed', () {
    // grabbed 20 minutes below its start and let go 50 minutes further down
    final moved = math.moved(at(tuesday, 540, 600), spot(tuesday, 560), spot(tuesday, 610));
    expect(moved, at(tuesday, 585, 645));
    expect(
      math.moved(at(tuesday, 540, 600), spot(tuesday, 560), spot(tuesday + 1, 560, 'b')),
      at(tuesday + 1, 540, 600, on: 'b'),
    );
  });

  test('an item off the grid comes onto it when it is moved', () {
    expect(math.moved(at(tuesday, 550, 600), spot(tuesday, 550), spot(tuesday, 580)), at(tuesday, 585, 635));
  });

  test('what may not change stays: the resource, or the time', () {
    final from = at(tuesday, 540, 600);
    expect(math.moved(from, spot(tuesday, 540), spot(tuesday, 600, 'b'), keepResource: true), at(tuesday, 600, 660));
    expect(
      math.moved(from, spot(tuesday, 540), spot(tuesday + 2, 600, 'b'), keepTime: true),
      at(tuesday, 540, 600, on: 'b'),
    );
  });

  test('moved to a day without hours, it keeps its hour over a clock change', () {
    final saturday = Day.of(2026, 3, 28);
    final moved = math.moved(at(saturday, 540, 1020), spot(saturday, null), spot(saturday + 1, null));
    expect(moved, at(saturday + 1, 540, 1020));
    expect(moved.start.toUtc().hour, 7, reason: 'summer time');
  });

  test('an end is pulled to a step and never past the start', () {
    final item = at(tuesday, 540, 600);
    Placement pulled(int from, int to, {bool start = false}) =>
        math.resized(item, spot(tuesday, from), spot(tuesday, to), start: start);
    expect(pulled(600, 652), at(tuesday, 540, 645));
    expect(pulled(600, 300), at(tuesday, 540, 555));
    expect(pulled(540, 500, start: true), at(tuesday, 495, 600));
    expect(pulled(540, 700, start: true), at(tuesday, 585, 600));
  });

  test('among days an end goes as many days further, and at least one is left', () {
    final days = math.drawn(spot(tuesday, null), spot(tuesday + 2, null));
    DayRange pulled(int by, {bool start = false}) {
      final to = math.resized(days, spot(tuesday, null), spot(tuesday + by, null), start: start);
      return daysOf(to.start, to.end, zone);
    }

    expect(pulled(1), DayRange(tuesday, tuesday + 3));
    expect(pulled(-9), DayRange.single(tuesday));
    expect(pulled(1, start: true), DayRange(tuesday + 1, tuesday + 2));
  });

  test('a new item is as long as it is drawn, or as usual after a tap', () {
    expect(math.placed(spot(tuesday, 548)), at(tuesday, 540, 600));
    expect(math.drawn(spot(tuesday, 548), spot(tuesday, 548)), at(tuesday, 540, 555));
    expect(math.drawn(spot(tuesday, 548), spot(tuesday, 641)), at(tuesday, 540, 645));
    expect(math.drawn(spot(tuesday, 641), spot(tuesday, 548)), at(tuesday, 540, 645), reason: 'drawn upwards');
    expect(math.placed(spot(tuesday, 1410)), at(tuesday, 1410, 1440), reason: 'the day ends');
    expect(math.placed(spot(tuesday, null)).allDay, isTrue);
    final days = math.drawn(spot(tuesday + 1, null), spot(tuesday, null));
    expect((days.allDay, daysOf(days.start, days.end, zone).toString()), (true, '2026-02-03..2026-02-04'));
  });

  test('keys move by steps and days, and never make an item empty', () {
    expect(math.nudged(at(tuesday, 540, 600), steps: 1), at(tuesday, 555, 615));
    expect(
      math.nudged(at(tuesday, 0, 60), steps: -1),
      Placement(start: zone.instantOf(tuesday - 1, 1425), end: zone.instantOf(tuesday, 45), resourceId: 'a'),
    );
    expect(math.nudged(at(tuesday, 540, 600), days: 7), at(tuesday + 7, 540, 600));
    expect(math.nudged(at(tuesday, 540, 600), steps: 2, endOnly: true), at(tuesday, 540, 630));
    expect(math.nudged(at(tuesday, 540, 555), steps: -1, endOnly: true), at(tuesday, 540, 555));
  });
}
