// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';

import 'surface.dart';
import 'words.dart';

/// The ground of a view: its lines, and closed time struck through lightly, so it is told from free time without its shade.
class GroundPainter extends CustomPainter {
  /// In the colours of the theme.
  GroundPainter.of(BuildContext context, this.surface, this.closed)
    : line = Theme.of(context).colorScheme.outlineVariant,
      shade = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.03),
      direction = Directionality.of(context);

  final BoardSurface surface;

  /// The rectangles nobody can book.
  final List<Rect> closed;
  final Color line;
  final Color shade;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    if (direction == TextDirection.rtl) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final pen = Paint()..color = line.withValues(alpha: line.a * 0.75);
    final faint = Paint()..color = line.withValues(alpha: line.a * 0.4);
    for (final rect in closed) {
      canvas
        ..drawRect(rect, Paint()..color = shade)
        ..save()
        ..clipRect(rect);
      for (var x = rect.left - rect.height; x < rect.right; x += 10) {
        canvas.drawLine(Offset(x, rect.bottom), Offset(x + rect.height, rect.top), faint);
      }
      canvas.restore();
    }
    final hours = surface.hours;
    if (hours != null) {
      final down = hours.axis == Axis.vertical;
      final halves = hours.hourExtent >= 72;
      for (var minute = hours.shown.from; minute < hours.shown.to; minute += halves ? 30 : 60) {
        final at = hours.offsetOf(minute);
        canvas.drawLine(
          down ? Offset(0, at) : Offset(at, 0),
          down ? Offset(size.width, at) : Offset(at, size.height),
          minute % 60 == 0 ? pen : faint,
        );
      }
    }
    if (hours?.axis != Axis.horizontal) {
      for (final x in surface.lefts) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), pen);
      }
    }
    if (hours?.axis != Axis.vertical) {
      for (final y in surface.tops) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), pen);
      }
    }
  }

  @override
  bool shouldRepaint(GroundPainter old) =>
      old.surface != surface || old.line != line || old.shade != shade || old.direction != direction;
}

/// The present moment as a line over the hours, moving on by itself.
class NowLine extends StatefulWidget {
  const NowLine({required this.surface, super.key});

  final BoardSurface surface;

  @override
  State<NowLine> createState() => _NowLineState();
}

class _NowLineState extends State<NowLine> {
  late final _minutely = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _minutely;
  }

  @override
  void dispose() {
    _minutely.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hours = widget.surface.hours!;
    final now = BoardScope.zoneOf(context).wallOf(BoardScope.nowOf(context));
    if (now.minute < hours.shown.from || now.minute >= hours.shown.to) return const SizedBox.shrink();
    final color = Theme.of(context).colorScheme.error;
    final at = hours.offsetOf(now.minute), down = hours.axis == Axis.vertical;
    return Stack(
      children: [
        for (var column = 0; column < widget.surface.lefts.length - 1; column++)
          if (widget.surface.cells.at(column, 0)?.day == now.day || !down)
            if (widget.surface.rectOfCell(column, 0) case final cell)
              PositionedDirectional(
                start: down ? cell.left : at - 1,
                top: down ? at - 1 : 0,
                width: down ? cell.width : 2,
                height: down ? 2 : widget.surface.size.height,
                child: ColoredBox(color: color),
              ),
      ],
    );
  }
}
