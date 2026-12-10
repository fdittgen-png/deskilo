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
