// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S5 -- Me's dial: a short choice of a few answers, each a chip with its glyph and its words, drawn like every other
// chip of Me. It is how "Who sees me" picks an audience for a part of the profile, and how the public card picks whose eyes
// it looks through. The chips wrap rather than shrink, so a large text size or a 320 dp phone keeps every word whole.
import 'package:flutter/material.dart';

import 'me_source_chip.dart';

/// One answer of a [MeDial].
@immutable
class MeDialOption<T> {
  const MeDialOption(this.value, this.label, this.icon);

  final T value;
  final String label;
  final IconData icon;
}

class MeDial<T> extends StatelessWidget {
  const MeDial({
    super.key,
    required this.id,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });

  /// Names the chips: `<id>-<the option's value>` (an enum by its name).
  final String id;
  final List<MeDialOption<T>> options;
  final T selected;

  /// The chip tapped, the chosen one included (it may open a detail, such as the chosen places).
  final ValueChanged<T> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) => MeChips(
    children: [
      for (final MeDialOption(:value, :label, :icon) in options)
        MergeSemantics(
          child: Semantics(
            inMutuallyExclusiveGroup: true,
            child: MeSourceChip(
              chipKey: ValueKey('$id-${value is Enum ? value.name : value}'),
              label: label,
              icon: icon,
              whole: true,
              selected: value == selected,
              onSelected: enabled ? () => onSelected(value) : null,
            ),
          ),
        ),
    ],
  );
}
