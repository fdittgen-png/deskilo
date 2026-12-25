// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import 'look.dart';

/// The ground an item stands on: tinted in its colour, a band of it along the side it begins on, a line around. Every view
/// draws its items on it, and a host gives what it shows beside a board, or draws in its own tiles, the same look with it.
class TileShape extends StatelessWidget {
  const TileShape({
    required this.color,
    this.stands = true,
    this.startsHere = true,
    this.endsHere = true,
    this.along = Axis.vertical,
    this.bandAtEnd = false,
    this.lifted = false,
    this.faint = false,
    this.outline,
    this.child,
    super.key,
  });

  final Color color;

  /// Whether it is settled. What still waits, or was called off, keeps only a breath of its colour.
  final bool stands;

  /// Whether the item begins, and ends, in this tile; where it goes on elsewhere the tile has no round corner.
  final bool startsHere;
  final bool endsHere;

  /// The direction time runs in.
  final Axis along;

  /// Whether the band stands on the other side: in a conversation, what the reader said themselves.
  final bool bandAtEnd;

  /// In the person's hand.
  final bool lifted;

  /// Left behind while it is carried, or on its way.
  final bool faint;

  /// Says more than the state: the critical path, a place where it cannot stay.
  final Color? outline;
  final Widget? child;

  /// How wide the band is, and how much of the colour the ground takes.
  static const double band = 4;
  static const double _tint = 0.2;
  static const double _breath = 0.06;

  /// The ground of [color] on [surface], for whoever has to know what is read on it.
  static Color groundOf(Color color, Color surface, {bool stands = true}) =>
      Color.alphaBlend(color.withValues(alpha: stands ? _tint : _breath), surface);

  /// [color] as it is drawn on a tile that is left behind.
  static Color shaded(Color color, {required bool faint}) => faint ? color.withValues(alpha: color.a * 0.4) : color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme, direction = Directionality.of(context);
    final round = Radius.circular(BoardLook.of(context).radius), down = along == Axis.vertical;
    Color shade(Color color) => shaded(color, faint: faint);
    return CustomPaint(
      painter: _TilePainter(
        corners: BorderRadiusDirectional.only(
          topStart: startsHere ? round : Radius.zero,
          topEnd: (down ? startsHere : endsHere) ? round : Radius.zero,
          bottomStart: (down ? endsHere : startsHere) ? round : Radius.zero,
          bottomEnd: endsHere ? round : Radius.zero,
        ).resolve(direction),
        fill: shade(groundOf(color, scheme.surface, stands: stands)),
        band: startsHere ? shade(stands ? color : scheme.outline) : null,
        line: outline ?? shade(stands ? color.withValues(alpha: 0.35) : scheme.outline),
        width: outline == null ? 1 : 2,
        shadow: lifted ? scheme.shadow : null,
        bandOnTheRight: (direction == TextDirection.rtl) != bandAtEnd,
      ),
      child: child,
    );
  }
}

class _TilePainter extends CustomPainter {
  const _TilePainter({
    required this.corners,
    required this.fill,
    required this.band,
    required this.line,
    required this.width,
    required this.shadow,
    required this.bandOnTheRight,
  });

  final BorderRadius corners;
  final Color fill;
  final Color? band;
  final Color line;
  final double width;
  final Color? shadow;
  final bool bandOnTheRight;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = corners.toRRect(Offset.zero & size);
    if (shadow case final shadow?) canvas.drawShadow(Path()..addRRect(shape), shadow, 6, false);
    canvas.drawRRect(shape, Paint()..color = fill);
    if (band case final band?) {
      canvas
        ..save()
        ..clipRRect(shape)
        ..drawRect(
          Rect.fromLTWH(bandOnTheRight ? size.width - TileShape.band : 0, 0, TileShape.band, size.height),
          Paint()..color = band,
        )
        ..restore();
    }
    canvas.drawRRect(
      shape.deflate(width / 2),
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }

  @override
  bool shouldRepaint(_TilePainter old) =>
      old.fill != fill ||
      old.band != band ||
      old.line != line ||
      old.width != width ||
      old.shadow != shadow ||
      old.corners != corners ||
      old.bandOnTheRight != bandOnTheRight;
}
