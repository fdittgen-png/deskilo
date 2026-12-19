// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The small line of a figure tile: the figure over its recent periods, drawn
// only when the series has enough known points to read as a line. It is a
// picture of what the tile already says: the figure and its worded change
// carry the meaning, so a screen reader never meets the line.
import 'package:flutter/material.dart';

/// The fewest known points a tile's line is drawn from: with fewer, the tile
/// shows its figure and its comparison alone. Two points are only the change
/// the tile already words.
@visibleForTesting
const int kpiTrendLineMinPoints = 3;

/// The height of a tile's line.
const double _height = 24;

/// The width of the stroke.
const double _stroke = 1.5;

/// The values of [values] that are known.
int _known(List<num?> values) => values.where((v) => v != null).length;

/// [values] oldest first as a small line; a null is a gap in the line, never
/// a zero. Nothing at all below [kpiTrendLineMinPoints] known values.
class KpiTrendLine extends StatelessWidget {
  const KpiTrendLine(this.values, {super.key});

  final List<num?> values;

  @override
  Widget build(BuildContext context) {
    if (_known(values) < kpiTrendLineMinPoints) return const SizedBox.shrink();
    return ExcludeSemantics(
      key: const ValueKey('kpi-trend-line'),
      child: CustomPaint(
        size: const Size(double.infinity, _height),
        painter: _LinePainter(
          values,
          Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.color);

  final List<num?> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final known = [for (final v in values) ?v];
    final low = known.reduce((a, b) => a < b ? a : b).toDouble();
    final high = known.reduce((a, b) => a > b ? a : b).toDouble();
    final room = size.height - _stroke;
    final step = values.length > 1 ? size.width / (values.length - 1) : 0.0;
    Offset at(int i, num v) => Offset(
      i * step,
      high == low
          ? size.height / 2
          : _stroke / 2 + room * (high - v.toDouble()) / (high - low),
    );
    final paint = Paint()
      ..color = color
      ..strokeWidth = _stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    // A gap lifts the pen: the next known point starts a new stretch.
    final path = Path();
    var down = false;
    for (final (i, v) in values.indexed) {
      if (v == null) {
        down = false;
        continue;
      }
      final p = at(i, v);
      if (down) {
        path.lineTo(p.dx, p.dy);
      } else {
        path.moveTo(p.dx, p.dy);
      }
      down = true;
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.color != color || !_same(old.values, values);

  static bool _same(List<num?> a, List<num?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
