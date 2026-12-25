// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Turns what an item stands for into its colour.
typedef ToneColor = Color Function(ColorScheme scheme, Object? tone);

/// The sizes and colours of a board. Register one in [ThemeData.extensions] to change them; everything else follows the
/// ambient [ColorScheme], so a board is light, dark or high-contrast with its app.
@immutable
class BoardLook extends ThemeExtension<BoardLook> {
  const BoardLook({
    this.tone = _schemeTone,
    this.hourExtent = 56,
    this.gutter = 56,
    this.rowExtent = 56,
    this.barExtent = 24,
    this.titleExtent = 168,
    this.minColumn = 80,
    this.radius = 8,
    this.motion = const Duration(milliseconds: 180),
  });

  final ToneColor tone;

  /// How tall an hour is where time runs down, how wide where it runs across, before zooming.
  final double hourExtent;

  /// The width of the hours beside the columns.
  final double gutter;

  /// The least height of a row (a room, a task).
  final double rowExtent;

  /// The height of an item drawn as a bar, with the space under it: in a month, over the days of a room, above the hours.
  /// Never less than its line of text takes. 24 is the least that suits a mouse, 50 suits a finger.
  final double barExtent;

  /// The width of the names beside the rows; where the days have too little room, places keep what their longest name needs.
  final double titleExtent;

  /// The narrowest a day or a resource is drawn before the board scrolls sideways. 80 keeps a whole week in sight on a
  /// small tablet, or beside a panel.
  final double minColumn;
  final double radius;
  final Duration motion;

  static BoardLook of(BuildContext context) => Theme.of(context).extension<BoardLook>() ?? const BoardLook();

  /// [extent] in the reader's size of text: a column that holds words grows as the words do. Measured on a line of text,
  /// because a system may enlarge small letters more than large ones.
  static double grown(BuildContext context, double extent) =>
      extent * MediaQuery.textScalerOf(context).scale(_letters) / _letters;

  /// The width of each of [count] columns in [room]. They share it; only where that is much less than [minColumn] they are
  /// wider and scroll, for nobody scrolls for a few pixels.
  static double columnIn(BuildContext context, double room, int count) {
    final least = grown(context, of(context).minColumn), share = room / count;
    return share < least * 0.9 ? least : share;
  }

  static const double _letters = 14;

  /// The height of one line in [style], in the reader's size of text.
  static double lineOf(BuildContext context, TextStyle? style) =>
      MediaQuery.textScalerOf(context).scale(style?.fontSize ?? _letters) * (style?.height ?? 1.35);

  /// The width that the longest of [texts] needs in [style], on one line.
  static double widthOf(BuildContext context, TextStyle? style, Iterable<String> texts) {
    final painter = TextPainter(
      text: TextSpan(text: texts.fold<String>('', (a, b) => b.length > a.length ? b : a), style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// [motion], or none when the person asked their device for less of it.
  static Duration motionOf(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false ? Duration.zero : of(context).motion;

  /// A number stands for a colour of the scheme, in a fixed order; anything else is the first.
  static Color _schemeTone(ColorScheme scheme, Object? tone) => switch (tone) {
    final int index when index % 3 == 1 => scheme.tertiary,
    final int index when index % 3 == 2 => scheme.secondary,
    _ => scheme.primary,
  };

  /// Every part has its default: another look is made by naming the parts that differ from it.
  @override
  BoardLook copyWith() => this;

  @override
  BoardLook lerp(BoardLook? other, double t) => other == null
      ? this
      : BoardLook(
          tone: t < 0.5 ? tone : other.tone,
          hourExtent: lerpDouble(hourExtent, other.hourExtent, t)!,
          gutter: lerpDouble(gutter, other.gutter, t)!,
          rowExtent: lerpDouble(rowExtent, other.rowExtent, t)!,
          barExtent: lerpDouble(barExtent, other.barExtent, t)!,
          titleExtent: lerpDouble(titleExtent, other.titleExtent, t)!,
          minColumn: lerpDouble(minColumn, other.minColumn, t)!,
          radius: lerpDouble(radius, other.radius, t)!,
          motion: t < 0.5 ? motion : other.motion,
        );
}
