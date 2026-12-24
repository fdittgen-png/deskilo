// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S4 -- one group of Me › Places: its header (fold, count, rename or remove my own), then its tiles. A tile is
// carried onto another group to move it there: held first on a phone, so scrolling stays scrolling, and picked up at
// once with a pointer. The group under a carried tile lights up. The drop and "Move to group…" go through the same
// command, so both give the same result.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/storage/space_prefs_store.dart';
import '../../../core/ui/me_kit/me_stagger.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../application/personal_spaces_view.dart';
import '../providers/space_prefs_provider.dart';
import 'me_space_group_actions.dart';
import 'me_spaces_chrome.dart';

/// How wide a carried tile is drawn under the finger or the pointer.
const double _carriedWidth = 280;

class MePlacesGroup extends ConsumerWidget {
  const MePlacesGroup({
    super.key,
    required this.group,
    required this.prefs,
    required this.columns,
    required this.hold,
    required this.card,
  });

  final PersonalSpaceGroup group;

  /// The person's layout as the page read it.
  final SpacePrefs prefs;

  /// Tiles side by side; 1 is a list.
  final int columns;

  /// True on a phone: a tile is held before it is carried.
  final bool hold;

  /// Draws one place.
  final Widget Function(PersonalSpaceRow row) card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final actions = MeSpaceGroupActions(ref);
    final notifier = ref.read(spacePrefsProvider.notifier);
    final (:id, :rows) = group;
    final folded = prefs.folded.contains(id);
    final tokens = MeTokens.of(context);
    return DragTarget<PersonalSpaceRow>(
      key: ValueKey('me-places-group-$id'),
      onWillAcceptWithDetails: (d) => personalSpaceGroupOf(d.data, prefs) != id,
      onAcceptWithDetails: (d) =>
          unawaited(actions.placeIn(context, d.data, id)),
      builder: (context, carried, _) => AnimatedContainer(
        duration: MeMotion.quick,
        margin: const EdgeInsets.only(bottom: MeSpace.s4),
        padding: const EdgeInsets.all(MeSpace.s2),
        decoration: BoxDecoration(
          color: carried.isEmpty ? null : tokens.accentTint,
          borderRadius: MeRadius.panelAll,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MeGroupHeader(
              id: id,
              title: MeSpaceGroupActions.nameOf(l10n, prefs, id),
              count: rows.length,
              folded: folded,
              own: prefs.groups.any((g) => g.id == id),
              onToggle: () => unawaited(notifier.toggleFolded(id)),
              onRename: () async {
                final name = await actions.askName(
                  context,
                  initial: MeSpaceGroupActions.nameOf(l10n, prefs, id),
                  exceptId: id,
                );
                if (name != null) await notifier.renameGroup(id, name);
              },
              onDelete: () => unawaited(notifier.removeGroup(id)),
            ),
            if (!folded)
              for (var i = 0; i < rows.length; i += columns)
                Padding(
                  padding: const EdgeInsets.only(bottom: MeSpace.s3),
                  child: _Line(
                    columns: columns,
                    tiles: [
                      // #4921 S9 -- the tiles arrive one after the other the first time
                      for (final (j, r) in rows.skip(i).take(columns).indexed)
                        MeStagger(key: ValueKey('me-stagger-${r.key}'), index: i + j, child: _carried(r)),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _carried(PersonalSpaceRow row) {
    final drawn = card(row);
    final feedback = SizedBox(
      width: _carriedWidth,
      child: Material(type: MaterialType.transparency, child: card(row)),
    );
    final left = Opacity(opacity: MeMotion.draggedOpacity, child: drawn);
    return hold
        ? LongPressDraggable<PersonalSpaceRow>(
            data: row,
            feedback: feedback,
            childWhenDragging: left,
            child: drawn,
          )
        : Draggable<PersonalSpaceRow>(
            data: row,
            feedback: feedback,
            childWhenDragging: left,
            child: drawn,
          );
  }
}

/// One line of tiles: [columns] equal slots, the last ones left empty.
class _Line extends StatelessWidget {
  const _Line({required this.columns, required this.tiles});

  final int columns;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    if (columns == 1) return tiles.single;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < columns; i++) ...[
          if (i > 0) const SizedBox(width: MeSpace.s3),
          Expanded(
            child: i < tiles.length ? tiles[i] : const SizedBox.shrink(),
          ),
        ],
      ],
    );
  }
}
