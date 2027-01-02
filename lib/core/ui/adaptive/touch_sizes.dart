// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A browser on a computer draws its buttons for a mouse, 24 to 32 px high, also in a window as narrow as a phone and on
// a tablet that says it is a computer. In such a window the controls take the sizes they have on a phone.
import 'package:flutter/material.dart';

import 'window_class.dart';

/// [child] with the sizes of a finger in a window as narrow as a phone, whatever the machine is; unchanged in a wider one.
class TouchSizes extends StatelessWidget {
  const TouchSizes({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final narrow = WindowClass.of(context) == WindowClass.compact;
    // one tree at every width: a resize across the boundary must not build the pages again
    return Theme(
      data: narrow
          ? theme.copyWith(materialTapTargetSize: MaterialTapTargetSize.padded, visualDensity: VisualDensity.standard)
          : theme,
      child: child,
    );
  }
}
