// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'kept_in_sight.dart';
import 'look.dart';

/// How an item looks, whatever the view: a band in its colour, its title, and as much of its time and detail as [size]
/// holds. Text keeps the text colours of the theme, and a state shows by a sign beside its colour.
class ItemTile extends StatelessWidget {
  const ItemTile({
    required this.title,
    required this.color,
    required this.size,
    this.times = '',
    this.starts = '',
    this.detail = '',
    this.status = ItemStatus.confirmed,
    this.startsHere = true,
    this.endsHere = true,
    this.along = Axis.vertical,
    this.lasts = true,
    this.lifted = false,
    this.faint = false,
    this.outline,
    this.sign,
    super.key,
  });

  final String title;
  final Color color;
  final Size size;
  final String times;

  /// Written instead of [times] where they do not fit.
  final String starts;
  final String detail;
  final ItemStatus status;

  /// Whether the item begins, and ends, in this tile; where it goes on elsewhere the tile has no round corner.
  final bool startsHere;
  final bool endsHere;

  /// The direction time runs in.
  final Axis along;

  /// Whether it takes time. Where two lines are all there is, what does keeps its time in sight and cuts its title; what
  /// only happens needs its title more.
  final bool lasts;

  /// In the person's hand.
  final bool lifted;

  /// Left behind while it is carried, or on its way.
  final bool faint;

  /// Says more than the state: the critical path, a place where it cannot stay.
  final Color? outline;

  /// Before the title of an item that stands.
  final IconData? sign;

  static TextStyle _style(BuildContext context) =>
      (Theme.of(context).textTheme.labelMedium ?? const TextStyle(fontSize: 12, height: 1.35)).copyWith(
        letterSpacing: 0,
      );

  /// The height of one line, for a view that has to leave room for it.
  static double lineHeight(BuildContext context) {
    final style = _style(context);
    return MediaQuery.textScalerOf(context).scale(style.fontSize ?? 12) * (style.height ?? 1.35);
  }

  /// The height of a tile with one line, and the space under it.
  static double lineExtent(BuildContext context) => lineHeight(context) + 8;

  /// [BoardLook.barExtent], or what one line takes where the text is larger.
  static double barExtent(BuildContext context) => math.max(BoardLook.of(context).barExtent, lineExtent(context));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme, direction = Directionality.of(context);
    final round = Radius.circular(BoardLook.of(context).radius);
    final down = along == Axis.vertical, stands = status == ItemStatus.confirmed;
    return CustomPaint(
      painter: _TilePainter(
        corners: BorderRadiusDirectional.only(
          topStart: startsHere ? round : Radius.zero,
          topEnd: (down ? startsHere : endsHere) ? round : Radius.zero,
          bottomStart: (down ? endsHere : startsHere) ? round : Radius.zero,
          bottomEnd: endsHere ? round : Radius.zero,
        ).resolve(direction),
        fill: _shade(Color.alphaBlend(color.withValues(alpha: stands ? 0.2 : 0.06), scheme.surface)),
        band: startsHere ? _shade(stands ? color : scheme.outline) : null,
        line: outline ?? _shade(stands ? color.withValues(alpha: 0.35) : scheme.outline),
        width: outline == null ? 1 : 2,
        shadow: lifted ? scheme.shadow : null,
        direction: direction,
      ),
      child: _TileWords(this),
    );
  }

  Color _shade(Color color) => faint ? color.withValues(alpha: color.a * 0.4) : color;
}

/// What [tile] says, as far as whole lines have room: its title, then its time, then its detail.
class _TileWords extends StatelessWidget {
  const _TileWords(this.tile);

  final ItemTile tile;

  @override
  Widget build(BuildContext context) {
    final ItemTile(:title, :detail, :size) = tile;
    final scheme = Theme.of(context).colorScheme;
    final style = ItemTile._style(context).copyWith(color: tile._shade(scheme.onSurface));
    final quiet = style.copyWith(color: tile._shade(scheme.onSurfaceVariant), fontWeight: FontWeight.w400);
    final lines = ((size.height - 6) / ItemTile.lineHeight(context)).floor().clamp(1, 99);
    final letter = MediaQuery.textScalerOf(context).scale(style.fontSize ?? 12) * 0.62, room = size.width - 14;
    bool holds(String words) => words.length * letter <= room;
    final when = holds(tile.times) ? tile.times : tile.starts;
    // low, it says its time and its detail on one line, the detail only where more than its first letters have room
    final both = detail.isNotEmpty && ((lines == 1 ? title.length : 0) + when.length + 10) * letter <= room;
    final low = [if (when.isNotEmpty) when, if (both) detail].join(', ');
    // too narrow for the sign and a few letters, the sign says more
    final titled = _sign == null || room > 5 * letter;
    final name = _name(style.fontSize, quiet.color, titled: titled);
    final under = titled && lines == 2 && when.isNotEmpty && (tile.lasts || holds(title));
    return KeptInSight(
      alignment: lines == 1 ? AlignmentDirectional.centerStart : AlignmentDirectional.topStart,
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: 10, end: 4, top: lines == 1 ? 0 : 4),
        child: under
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(name, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                    low,
                    style: quiet,
                    maxLines: 1,
                    softWrap: false,
                    overflow: both ? TextOverflow.ellipsis : TextOverflow.fade,
                  ),
                ],
              )
            : _together(
                [
                  name,
                  if (titled)
                    for (final words in lines == 1 ? ['  $low'] : ['\n$when', '\n$detail'])
                      if (words.trim().isNotEmpty) TextSpan(text: words, style: quiet),
                ],
                style: style,
                lines: lines,
                whole: '$title $when $detail'.split(' ').every(holds),
              ),
      ),
    );
  }

  /// [parts] as one text. No word and no time is cut in two: where they are not [whole] the lines end at the edge.
  Widget _together(List<InlineSpan> parts, {required TextStyle style, required int lines, required bool whole}) =>
      Text.rich(
        TextSpan(children: parts),
        style: style,
        maxLines: lines,
        softWrap: whole,
        overflow: whole ? TextOverflow.ellipsis : TextOverflow.fade,
      );

  /// The title behind the sign of its state.
  TextSpan _name(double? size, Color? color, {required bool titled}) => TextSpan(
    children: [
      if (_sign case final sign?)
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 3),
            child: Icon(sign, size: size, color: color),
          ),
        ),
      if (titled)
        TextSpan(
          text: tile.title,
          style: tile.status == ItemStatus.cancelled ? const TextStyle(decoration: TextDecoration.lineThrough) : null,
        ),
    ],
  );

  IconData? get _sign => switch (tile.status) {
    ItemStatus.confirmed => tile.sign,
    ItemStatus.waiting => Icons.hourglass_top_rounded,
    ItemStatus.cancelled => Icons.block_rounded,
  };
}

class _TilePainter extends CustomPainter {
  const _TilePainter({
    required this.corners,
    required this.fill,
    required this.band,
    required this.line,
    required this.width,
    required this.shadow,
    required this.direction,
  });

  final BorderRadius corners;
  final Color fill;
  final Color? band;
  final Color line;
  final double width;
  final Color? shadow;
  final TextDirection direction;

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
          Rect.fromLTWH(direction == TextDirection.rtl ? size.width - 4 : 0, 0, 4, size.height),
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
      old.direction != direction;
}
