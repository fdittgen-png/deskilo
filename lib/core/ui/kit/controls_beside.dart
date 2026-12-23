// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 -- a page of controls and the content they steer (a calendar's month and the chosen day, a feed's decisions
// and filters and its entries). Where the room holds both, the controls stand in a column of their own beside the
// content, each scrolling on its own, so neither is a phone's column in the middle of the desk; in a narrow room the
// page lays them out one above the other itself.
import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../adaptive/window_class.dart';

/// The measures of a [ControlsBeside] page.
abstract final class ControlsBesideMetrics {
  /// The share of the room the controls' column takes, and its bounds.
  static const double share = 0.32;

  // content-fit: a month grid keeps day cells a finger wide and a filter line its chips on two rows
  static const double minWidth = 320;

  // content-fit: wider, a month grid's cells grow past what a date needs and take the content's room
  static const double maxWidth = 440;

  /// Whether a room [box] holds the controls beside the content: the expanded window class and wider.
  static bool fits(BoxConstraints box) =>
      WindowClass.ofWidth(box.maxWidth).atLeast(WindowClass.expanded);

  /// The width of the controls' column in a room [width] wide.
  static double width(double width) => (width * share).clamp(minWidth, maxWidth);

  /// On a phone held sideways the height is what is scarce: the controls take a larger share, so a month grid
  /// stays whole in the few rows of height there are.
  static const double sidewaysShare = 0.42;

  // content-fit: a month grid's seven columns and the controls' segmented buttons keep their words on a phone held sideways
  static const double sidewaysMinWidth = 300;

  // content-fit: wider, the day beside the controls loses the width its rows need
  static const double sidewaysMaxWidth = 520;

  /// The width of the controls' column on a phone held sideways, [width] wide.
  static double sidewaysWidth(double width) => (width * sidewaysShare).clamp(sidewaysMinWidth, sidewaysMaxWidth);
}

/// [controls] in a column beside [content]. The page decides with [ControlsBesideMetrics.fits] when to use it and
/// lays out its narrow room itself.
class ControlsBeside extends StatelessWidget {
  const ControlsBeside({
    super.key,
    required this.id,
    required this.controls,
    required this.content,
    this.sideways = false,
    this.atEnd = false,
  });

  /// Names the parts' keys: `<id>-controls` (the column), `<id>-content`.
  final String id;
  final List<Widget> controls;
  final Widget content;

  /// A phone held sideways: the controls take [ControlsBesideMetrics.sidewaysWidth].
  final bool sideways;

  /// The controls stand after the content, at the end of the line: for a page whose content comes first.
  final bool atEnd;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Tab walks the two columns in the order they are read.
      final columns = [
        FocusTraversalGroup(
          child: SizedBox(
            width: sideways
                ? ControlsBesideMetrics.sidewaysWidth(box.maxWidth)
                : ControlsBesideMetrics.width(box.maxWidth),
            child: SingleChildScrollView(
              key: ValueKey('$id-controls'),
              primary: false,
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: controls,
              ),
            ),
          ),
        ),
        const VerticalDivider(key: ValueKey('split-divider'), width: 1),
        Expanded(
          child: FocusTraversalGroup(
            child: KeyedSubtree(key: ValueKey('$id-content'), child: content),
          ),
        ),
      ];
      return Row(
        key: ValueKey('$id-beside'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: atEnd ? columns.reversed.toList() : columns,
      );
    },
  );
}
