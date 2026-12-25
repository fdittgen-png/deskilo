// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math';

import 'package:flutter/material.dart';

import '../adaptive/page_measures.dart';

/// Entries beside each other, in as many columns as give each the room its words need; one under the other on a phone, and
/// for whoever reads large letters.
class MeColumns extends StatelessWidget {
  const MeColumns({super.key, required this.children, this.least = entry});

  final List<Widget> children;

  /// The least a column takes, at the reader's normal size.
  final double least;

  /// What a face, a name and a short line of an entry need.
  static const double entry = 300; // content-fit: a face, a name and a short line stand beside each other

  /// What an entry needs that has more to say or to do.
  static const double wide = 400; // content-fit: the words of an entry and its button stand on one line

  /// How many columns of [least] there are in [room].
  static int fitting(BuildContext context, double room, {double least = entry}) =>
      max(1, room ~/ MediaQuery.textScalerOf(context).scale(least));

  /// [children] in lines of [columns], for a list that builds a line when it comes into sight.
  static List<Widget> lines(List<Widget> children, int columns) => columns == 1
      ? children
      : [
          for (var first = 0; first < children.length; first += columns)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = first; i < first + columns; i++)
                  Expanded(
                    child: i < children.length
                        // the keyboard and a screen reader go through one entry before the next
                        ? FocusTraversalGroup(child: Semantics(container: true, child: children[i]))
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
        ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: lines(children, fitting(context, room.maxWidth, least: least)),
    ),
  );
}

/// Lines to read or to fill in, no wider than an eye follows and a hand reaches; they begin where the page's name does.
class MeReadingColumn extends StatelessWidget {
  const MeReadingColumn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.topStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: kReadingColumnWidth),
      child: child,
    ),
  );
}
