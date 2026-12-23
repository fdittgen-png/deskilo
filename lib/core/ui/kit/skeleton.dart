// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The grey shapes a page shows where a text or a picture will stand while it
// is read, so that nothing jumps when it arrives and no empty name is shown.
// Still, never animated: they hold under reduced motion too. They say nothing
// to a screen reader; the page that shows them says what is loading.
import 'package:flutter/material.dart';

import '../../theme/app_radius.dart';

/// A block in the surface's own tone, as wide as its place unless [width] is
/// given; [round] makes it the circle of a picture.
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({
    required this.height,
    this.width,
    this.round = false,
    super.key,
  });

  final double height;
  final double? width;
  final bool round;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      shape: round ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: round ? null : AppRadius.smAll,
    ),
  );
}

/// One line of text still to come, as high as the letters of [style] (the
/// surrounding text's without it) at the reader's text size.
class SkeletonLine extends StatelessWidget {
  const SkeletonLine({this.width = nameWidth, this.style, super.key});

  /// About the width of a person's name in a title.
  static const double nameWidth = 144;

  /// About the width of a time or a short count.
  static const double shortWidth = 48;

  final double width;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => SkeletonBlock(
    width: width,
    height: MediaQuery.textScalerOf(context).scale(
      style?.fontSize ??
          DefaultTextStyle.of(context).style.fontSize ??
          kDefaultFontSize,
    ),
  );
}
