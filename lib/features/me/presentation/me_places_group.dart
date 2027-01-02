// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One group of My places: its heading (fold, count, rename or remove my own), then its places. A place is carried onto
// another group to move it there: held first on a phone, so scrolling stays scrolling, and picked up at once with a
// pointer. The group under a carried place lights up. The drop and "Move to group…" go through the same command, so both
// give the same result. The houses of an organisation are a group of their own that nothing is carried into or out of; under
// them stand the organisation's other houses, which the person may ask to join.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/storage/space_prefs_store.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_stagger.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../workspace/domain/organisation.dart';
import '../../workspace/presentation/screens/organisation_overview_screen.dart';
import '../application/personal_spaces_view.dart';
import '../providers/space_prefs_provider.dart';
import 'me_other_houses.dart';
import 'me_space_group_actions.dart';
import 'me_spaces_chrome.dart';

/// How wide a carried place is drawn under the finger or the pointer.
const double _carriedWidth = 320;

class MePlacesGroup extends ConsumerWidget {
  const MePlacesGroup({
    super.key,
    required this.group,
    required this.prefs,
    required this.beside,
    required this.hold,
    required this.place,
    this.organisation,
    this.others = false,
  });

  /// The group of the places the person has left: it stands last, and nothing is carried out of it or onto it.
  static const String pastId = 'past';

  final PersonalSpaceGroup group;

  /// The person's layout as the page read it.
  final SpacePrefs prefs;

  /// Whether the places stand beside each other where the page has room for it, or one under the other.
  final bool beside;

  /// True on a phone: a place is held before it is carried.
  final bool hold;

  /// Draws one place.
  final Widget Function(PersonalSpaceRow row) place;

  /// The organisation whose houses these are.
  final Organisation? organisation;

  /// Whether the organisation's other houses stand under them: not where the page is narrowed to some of my places.
  final bool others;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final actions = MeSpaceGroupActions(ref);
    final notifier = ref.read(spacePrefsProvider.notifier);
    final (:id, :rows) = group;
    final folded = prefs.folded.contains(id), house = organisation, tokens = MeTokens.of(context);
    final past = house == null && id == pastId;
    final places = [
      // they arrive one after the other the first time
      for (final (i, row) in rows.indexed)
        MeStagger(
          key: ValueKey('me-stagger-${row.key}'),
          index: i,
          child: house == null && !past ? _carried(row, tokens) : place(row),
        ),
    ];
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeGroupHeader(
          id: id,
          title: past ? l10n.mySpacesFilterHistory : house?.name ?? MeSpaceGroupActions.nameOf(l10n, prefs, id),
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
          onOverview: house == null ? null : () => unawaited(OrganisationOverviewScreen.open(context, house.id)),
        ),
        if (!folded) ...[
          if (beside) MeColumns(least: MeColumns.wide, children: places) else ...places,
          if (house != null && others)
            MeOtherHouses(
              organisationId: house.id,
              beside: beside,
              shown: {
                for (final row in rows)
                  for (final side in row.sides) side.local?.id ?? side.ref.workspaceId,
              },
            ),
        ],
      ],
    );
    if (house != null || past) return KeyedSubtree(key: ValueKey('me-places-group-$id'), child: content);
    return DragTarget<PersonalSpaceRow>(
      key: ValueKey('me-places-group-$id'),
      onWillAcceptWithDetails: (d) => personalSpaceGroupOf(d.data, prefs) != id,
      onAcceptWithDetails: (d) =>
          unawaited(actions.placeIn(context, d.data, id)),
      builder: (context, carried, _) => AnimatedContainer(
        duration: MeMotion.quick,
        decoration: BoxDecoration(
          color: carried.isEmpty ? null : tokens.accentTint,
          borderRadius: MeRadius.panelAll,
        ),
        child: content,
      ),
    );
  }

  /// The place of [row], which can be taken up and carried onto another group.
  Widget _carried(PersonalSpaceRow row, MeTokens tokens) {
    final drawn = place(row);
    final feedback = SizedBox(
      width: _carriedWidth,
      // on a ground of its own: what it passes over does not show through its words
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: MeRadius.cardAll, boxShadow: MeElevation.e2(tokens)),
        child: Material(
          key: const ValueKey('me-place-carried'),
          color: tokens.surface,
          borderRadius: MeRadius.cardAll,
          child: Padding(padding: const EdgeInsets.all(MeSpace.s2), child: place(row)),
        ),
      ),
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
