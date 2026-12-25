// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 -- a business as a chip: its hue as a dot, its name, selected or not. One business keeps one hue on every
// Me surface (MeTokens.sourceHueOf), so the person learns it once. "All" is the same chip with no dot.
import 'package:flutter/material.dart';

import 'me_tokens.dart';

class MeSourceChip extends StatelessWidget {
  const MeSourceChip({
    super.key,
    required this.chipKey,
    required this.label,
    required this.selected,
    this.onSelected,
    this.hue,
    this.icon,
    this.iconColor,
    this.whole = false,
  });

  final Key chipKey;
  final String label;
  final bool selected;

  /// Null for a chip that only says where something comes from, such as a thread's shared businesses.
  final VoidCallback? onSelected;

  /// The business's hue; null for a chip of no one business ("All").
  final Color? hue;

  /// What stands in place of the dot when there is no hue, in a colour of its own where it has one.
  final IconData? icon;
  final Color? iconColor;

  /// Whether its words go on in a second line rather than being cut: they are an answer and not a name.
  final bool whole;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), onSelected = this.onSelected, icon = this.icon;
    final Widget? sign = hue != null
        ? Center(
            child: Container(
              width: MeSpace.s3,
              height: MeSpace.s3,
              decoration: BoxDecoration(color: hue, shape: BoxShape.circle),
            ),
          )
        : icon == null
        ? null
        : Icon(icon, size: MeSpace.s4, color: iconColor ?? (selected ? t.accent : t.secondaryText));
    final style = ChipTheme.of(context).labelStyle;
    return RawChip(
      key: chipKey,
      avatar: sign,
      showCheckmark: false,
      label: Text(label, maxLines: whole ? 3 : 1, softWrap: whole, overflow: TextOverflow.ellipsis),
      labelStyle: selected ? style?.meSelected : style,
      selected: selected,
      onSelected: onSelected == null ? null : (_) => onSelected(),
    );
  }
}

/// Chips that go on in a next line, as far apart downwards as sideways: a chip that keeps a finger's room around itself
/// brings that distance along.
class MeChips extends StatelessWidget {
  const MeChips({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: MeSpace.s2,
    runSpacing: Theme.of(context).materialTapTargetSize == MaterialTapTargetSize.padded ? 0 : MeSpace.s2,
    children: children,
  );
}
