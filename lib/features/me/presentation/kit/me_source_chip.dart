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
  });

  final Key chipKey;
  final String label;
  final bool selected;

  /// Null for a chip that only says where something comes from, such as a thread's shared businesses.
  final VoidCallback? onSelected;

  /// The business's hue; null for a chip of no one business ("All").
  final Color? hue;

  /// What stands in place of the dot when there is no hue.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final text = Theme.of(context).textTheme.labelLarge
        ?.copyWith(color: selected ? t.accent : t.text);
    const dot = MeSpace.s3;
    return Semantics(
      selected: selected,
      button: onSelected != null,
      child: Material(
        color: selected ? t.accentTint : t.surface,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? t.accent : t.interactiveBorder),
        ),
        child: InkWell(
          key: chipKey,
          customBorder: const StadiumBorder(),
          onTap: onSelected,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: MeLayout.minTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hue case final h?)
                    Container(
                      width: dot,
                      height: dot,
                      decoration: BoxDecoration(
                        color: h,
                        shape: BoxShape.circle,
                      ),
                    )
                  else if (icon case final i?)
                    Icon(
                      i,
                      size: MeSpace.s5,
                      color: selected ? t.accent : t.secondaryText,
                    ),
                  const SizedBox(width: MeSpace.s2),
                  Flexible(
                    child: Text(
                      label,
                      style: selected ? text?.meSelected : text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
