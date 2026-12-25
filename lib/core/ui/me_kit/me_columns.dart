// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math';

import 'package:flutter/material.dart';

/// Entries beside each other, in as many columns as give each the room its words need; one under the other on a phone, and
/// for whoever reads large letters.
class MeColumns extends StatelessWidget {
  const MeColumns({super.key, required this.children, this.least = entry});

  final List<Widget> children;

  /// The least a column takes, at the reader's normal size.
  final double least;

  /// What a face, a name and a short line of an entry need.
  static const double entry = 300;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final columns = max(1, room.maxWidth ~/ MediaQuery.textScalerOf(context).scale(least));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var first = 0; first < children.length; first += columns)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = first; i < first + columns; i++)
                  Expanded(child: i < children.length ? children[i] : const SizedBox.shrink()),
              ],
            ),
        ],
      );
    },
  );
}
