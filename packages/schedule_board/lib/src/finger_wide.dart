// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// [columns] side by side, each as wide as a finger needs. On the smallest phones the outer two then go a few pixels past
/// the sides, which hides nothing that is written in them; where it would hide more, the columns stay narrower.
class FingerWide extends StatelessWidget {
  const FingerWide({required this.columns, required this.child, super.key});

  final int columns;
  final Widget child;

  static const double _finger = 48;

  /// What may go past each side.
  static const double _past = 8;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final wide = columns * _finger, fits = wide <= room.maxWidth + 2 * _past;
      final width = fits ? math.max(room.maxWidth, wide) : room.maxWidth;
      return ClipRect(
        child: OverflowBox(minWidth: width, maxWidth: width, child: child),
      );
    },
  );
}
