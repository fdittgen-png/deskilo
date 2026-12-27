// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The part of a canvas a plan is fitted into, clear of the controls that float
// over it: the whole canvas while no control touches the plan, and otherwise
// the free part that shows the plan largest.
import 'dart:math' as math;
import 'dart:ui';

import 'package:deskilo/core/ui/canvas_fit.dart';
import 'package:flutter_test/flutter_test.dart';

const _viewport = Size(400, 300);

/// The area for a [drawing] that fills the room it gets.
Rect _area(Size drawing, List<Rect> covered) => clearFitArea(
  _viewport,
  drawing,
  covered,
  (a) => math.min(a.width / drawing.width, a.height / drawing.height),
);

void main() {
  test('without a control the whole canvas is free', () {
    expect(_area(const Size(100, 100), const []), Offset.zero & _viewport);
  });

  test('a control beside the plan changes nothing', () {
    // A square plan is 300 wide in the middle: 50 stay free on either side.
    const corner = Rect.fromLTWH(360, 0, 40, 60);
    expect(_area(const Size(100, 100), const [corner]), Offset.zero & _viewport);
  });

  test('a wide plan goes under a flat control, a tall one beside it', () {
    const corner = Rect.fromLTWH(200, 0, 200, 60);
    expect(_area(const Size(400, 200), const [corner]), const Rect.fromLTRB(0, 60, 400, 300));
    const column = Rect.fromLTWH(340, 0, 60, 280);
    expect(_area(const Size(360, 300), const [column]), const Rect.fromLTRB(0, 0, 340, 300));
  });

  test('two controls are both kept clear', () {
    const covered = [Rect.fromLTWH(240, 0, 160, 60), Rect.fromLTWH(340, 150, 60, 150)];
    final area = _area(const Size(300, 200), covered);
    expect(covered.any(area.overlaps), isFalse);
  });

  test('a canvas that is covered whole is the answer itself', () {
    expect(
      _area(const Size(100, 100), [Offset.zero & _viewport]),
      Offset.zero & _viewport,
    );
  });
}
