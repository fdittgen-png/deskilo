// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show BoardLook, TileShape;

import '../../../core/ui/me_kit/me_tokens.dart';

/// A place on the map, as the block a date of it is in the calendar: tinted in its colour, with a band of it along the
/// side its name begins on. The selected one is filled with the colour and points at its place.
class DirectoryMapPin extends StatelessWidget {
  const DirectoryMapPin({
    super.key,
    required this.name,
    required this.hue,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color hue;
  final bool selected;
  final VoidCallback onTap;

  /// How tall it is with its tail, in the reader's letters.
  static double heightOf(BuildContext context) =>
      BoardLook.lineOf(context, Theme.of(context).textTheme.labelLarge).ceilToDouble() +
      2 * MeSpace.s2 +
      MeSpace.s5 +
      MeSpace.hair;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final words = InkWell(
      key: key == null ? null : ValueKey('${(key! as ValueKey<String>).value}-tap'),
      borderRadius: MeRadius.entryAll,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MeSpace.s3, vertical: MeSpace.s2),
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: selected ? t.surface : t.text),
        ),
      ),
    );
    return Semantics(
      label: name,
      button: true,
      selected: selected,
      child: Column(
        // the tail ends at the place, however tall the letters are
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: selected ? hue : null,
              borderRadius: MeRadius.entryAll,
              boxShadow: MeElevation.e3(t),
            ),
            child: selected
                ? Material(type: MaterialType.transparency, child: words)
                : TileShape(
                    color: hue,
                    child: Material(type: MaterialType.transparency, child: words),
                  ),
          ),
          // the little tail that points at the place
          Icon(Icons.arrow_drop_down, size: MeSpace.s5, color: hue),
        ],
      ),
    );
  }
}

/// Several workspaces close together: one round bubble with how many.
class DirectoryClusterBubble extends StatelessWidget {
  const DirectoryClusterBubble({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    return Semantics(
      label: '$count',
      button: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: t.accent,
          shape: BoxShape.circle,
          border: Border.all(color: t.surface, width: MeSpace.s1),
          boxShadow: MeElevation.e3(t),
        ),
        child: Center(
          child: ExcludeSemantics(
            child: Text('$count', style: Theme.of(context).textTheme.titleSmall?.copyWith(color: t.onAccent)),
          ),
        ),
      ),
    );
  }
}
