// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:ui';

/// Content-pixel fit rectangle from a plan's used-cell [bounds] and the
/// canvas cell size — the box [CanvasControls.fitBounds] auto-fits to view.
Rect? fitRectFromCells(
  ({int x, int y, int w, int h})? bounds,
  double cellSize,
) {
  if (bounds == null) return null;
  return Rect.fromLTWH(
    bounds.x * cellSize,
    bounds.y * cellSize,
    bounds.w * cellSize,
    bounds.h * cellSize,
  );
}

/// The part of a [viewport] to fit a drawing into so that none of the
/// [covered] rectangles, where controls float, lies on the drawing.
///
/// [scaleFor] says how large the drawing gets in an area, and [drawing] is its
/// unscaled size; the drawing stands in the middle of the area. For every
/// control the area may stay whole or end at one of the control's four sides,
/// and of the areas that keep the drawing clear the one that shows it largest
/// wins. The whole viewport wins a tie, so a plan that no control touches
/// stays in the middle. Where nothing keeps it clear the viewport is the
/// answer.
Rect clearFitArea(
  Size viewport,
  Size drawing,
  List<Rect> covered,
  double Function(Rect area) scaleFor,
) {
  final whole = Offset.zero & viewport;
  var areas = [whole];
  for (final c in covered) {
    areas = [
      for (final a in areas) ...[
        a,
        Rect.fromLTRB(a.left, a.top, c.left.clamp(a.left, a.right), a.bottom),
        Rect.fromLTRB(a.left, c.bottom.clamp(a.top, a.bottom), a.right, a.bottom),
        Rect.fromLTRB(a.left, a.top, a.right, c.top.clamp(a.top, a.bottom)),
        Rect.fromLTRB(c.right.clamp(a.left, a.right), a.top, a.right, a.bottom),
      ],
    ];
  }
  Rect? best;
  var bestScale = 0.0;
  for (final area in areas) {
    if (area.isEmpty) continue;
    final scale = scaleFor(area);
    final shown = Rect.fromCenter(
      center: area.center,
      width: drawing.width * scale,
      height: drawing.height * scale,
    );
    if (scale > bestScale && !covered.any(shown.overlaps)) {
      best = area;
      bestScale = scale;
    }
  }
  return best ?? whole;
}
