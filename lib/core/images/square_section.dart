// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which square of a picture is kept. Pure numbers: the drawing of it is the business of whoever has the engine.
import 'dart:math' as math;

/// A square laid over a picture: where it lies, how close it is, or the whole picture with room beside it.
class SquareSection {
  const SquareSection({this.x = _middle, this.y = _middle, this.zoom = 1, this.whole = false});

  static const double _middle = 0.5;

  /// The closest a section goes: closer, a logo is only its own pixels.
  static const double closest = 5;

  /// Where it lies in the room it has, from 0 (left, top) to 1 (right, bottom).
  final double x, y;

  /// How close it is: 1 is the largest square within the picture.
  final double zoom;

  /// Whether the picture is fitted into the square instead of cut, for a wide logo.
  final bool whole;

  /// The square in the pixels of a picture of [width] by [height]; reaching over its rim where the [whole] is kept.
  ({double left, double top, double side}) of(double width, double height) {
    if (whole) {
      final side = math.max(width, height);
      return (left: (width - side) / 2, top: (height - side) / 2, side: side);
    }
    final side = math.min(width, height) / zoom;
    return (left: x * (width - side), top: y * (height - side), side: side);
  }

  /// It, moved over a picture of [width] by [height] by [across] and [down], both in shares of its own side; it stays
  /// within the picture.
  SquareSection moved(double across, double down, {required double width, required double height}) {
    final at = of(width, height);
    double along(double was, double by, double room) => room <= 0 ? _middle : (was + by * at.side / room).clamp(0.0, 1.0);
    return SquareSection(
      x: along(x, across, width - at.side),
      y: along(y, down, height - at.side),
      zoom: zoom,
      whole: whole,
    );
  }

  /// It, as close as [zoom] says, no closer than [closest].
  SquareSection zoomed(double zoom) => SquareSection(x: x, y: y, zoom: zoom.clamp(1.0, closest), whole: whole);

  /// It, with the [whole] picture or a part of it.
  SquareSection keeping({required bool whole}) => SquareSection(x: x, y: y, zoom: zoom, whole: whole);
}
