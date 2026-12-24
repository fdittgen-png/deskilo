// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';

import 'look.dart';

/// As high as its [child], and in motion while that grows or shrinks; at once where a person wants less motion.
class Growing extends StatelessWidget {
  const Growing({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final motion = BoardLook.motionOf(context);
    // without a duration it would ask for a new layout while it is laid out
    if (motion == Duration.zero) return child;
    return AnimatedSize(duration: motion, alignment: Alignment.bottomCenter, child: child);
  }
}
