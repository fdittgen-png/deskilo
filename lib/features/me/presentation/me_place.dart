// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One place of the person: its business in its colour, where they stand there, and the one button their state there allows.
// Both sides of a business with a test side are one entry, the test side as a line of it. What the person keeps about the
// place (the heart, their review, its group and its order) stands behind the three dots. Review, group and order are kept on
// this device; the heart is kept on the account by reference (AccountFavoriteCommand), this device's copy being the
// fallback when the account refuses it or cannot be reached.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/shell/space_entry.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/storage/space_prefs_store.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/kit/row_menu.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_menu.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/tap_room.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace.dart';
import '../application/personal_spaces_view.dart';
import '../domain/personal_workspace_refs.dart';
import '../domain/space_pairs.dart';
import '../providers/me_providers.dart';
import '../providers/space_prefs_provider.dart';
import 'me_space_group_actions.dart';
import 'personal_refs_section.dart';
import 'space_row_controls.dart';

/// Move up and Move down of a place; a null side is at its end.
typedef PersonalSpaceMove = ({VoidCallback? up, VoidCallback? down});

class MePlace extends ConsumerStatefulWidget {
  const MePlace({
    super.key,
    required this.row,
    required this.prefs,
    this.hosted = false,
    this.move,
    required this.onMoveToGroup,
  });

  final PersonalSpaceRow row;

  /// Whether it says on which server it lives: as soon as the person's places live on more than one.
  final bool hosted;

  /// The person's layout as the page read it (never a default).
  final SpacePrefs prefs;

  /// Null where the places follow a sort and not the hand.
  final PersonalSpaceMove? move;
  final VoidCallback onMoveToGroup;

  @override
  ConsumerState<MePlace> createState() => _MePlaceState();
}

class _MePlaceState extends ConsumerState<MePlace> {
  final _menu = GlobalKey<RowMenuState>();

  PersonalSpaceRow get _row => widget.row;

  @override
  Widget build(BuildContext context) {
    // the heart's command lives while a place shows it (MeSpaceGroupActions.setFavorite reads it)
    ref.watch(accountFavoriteCommandProvider);
    final l10n = context.l10n, main = _row.main, id = main.ref.networkId;
    final name = main.ref.label ?? l10n.meRefUnnamed, hue = MeTokens.of(context).sourceHueOf(id);
    final test = _row.testSide, stars = widget.prefs.ratings[_row.key];
    return RowMenu(
      key: _menu,
      keyPrefix: 'my-space',
      actions: _acts(l10n),
      button: RowMenuButton.none,
      // a press picks the place up to carry it onto a group
      pressed: false,
      child: KeyedSubtree(
        key: ValueKey('my-space-$id'),
        child: MeEntry(
          title: name,
          hue: hue,
          standing: switch (main.ref.status) {
            RefStatus.pending => MeStanding.waiting,
            RefStatus.paused || RefStatus.exited => MeStanding.past,
            _ => MeStanding.settled,
          },
          face: MeFace.business(name, hue: hue),
          corner: stars == null ? null : _Stars(stars: stars),
          lines: [
            Text(
              placeStanding(l10n, main),
              key: ValueKey('my-space-state-$id'),
              style: main.ref.freshness == RefFreshness.unavailable
                  ? TextStyle(color: MeTokens.of(context).states.warning)
                  : null,
            ),
            if (widget.hosted)
              Text(
                main.host == PersonalSpaceHost.here ? l10n.mySpacesHostHere : l10n.mySpacesHostElsewhere,
                key: ValueKey('my-space-host-$id'),
              ),
            if (test != null) _TestSide(entry: test),
          ],
          button: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Builder(
                builder: (button) => IconButton(
                  key: ValueKey('my-space-more-${_row.key}'),
                  tooltip: l10n.spaceOptions(name),
                  iconSize: MeSpace.s5,
                  icon: const Icon(Icons.more_horiz_rounded),
                  onPressed: () => unawaited(_menu.currentState?.open(anchor: button)),
                ),
              ),
              ?_button(l10n, main),
            ],
          ),
          buttonOpens: true,
          onTap: switch ((main.action, main.local)) {
            (PersonalSpaceAction.open, final local?) => () => openMySpace(ref, context, local),
            (PersonalSpaceAction.requestStatus, _) => () => context.push(Routes.applications),
            _ => null,
          },
        ),
      ),
    );
  }

  /// The one button the state of [entry] allows, or null.
  Widget? _button(AppLocalizations l10n, PersonalSpaceEntry entry) {
    final id = entry.ref.networkId;
    return switch ((entry.action, entry.local)) {
      (PersonalSpaceAction.open, final local?) => FilledButton.tonal(
        key: ValueKey('my-space-open-$id'),
        onPressed: () => openMySpace(ref, context, local),
        child: Text(entry.isTest ? l10n.mySpacesOpenTest : l10n.mySpacesOpen),
      ),
      (PersonalSpaceAction.requestStatus, _) => FilledButton.tonal(
        key: ValueKey('my-space-request-$id'),
        onPressed: () => context.push(Routes.applications),
        child: Text(l10n.meNeedsVerbView, semanticsLabel: l10n.mySpacesRequestStatus),
      ),
      _ => null,
    };
  }

  /// What the person keeps about this place.
  List<RowAction> _acts(AppLocalizations l10n) {
    final key = _row.key, favorite = _row.favoriteIn(widget.prefs);
    RowAction act(String id, String label, IconData icon, FutureOr<void> Function() onSelected, {String? not}) =>
        // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
        RowAction(id: '$id-$key', label: label, icon: icon, onSelected: onSelected, disabledReason: not);
    void nothing() {}
    return [
      act(
        'favorite',
        favorite ? l10n.spaceFavoriteRemove : l10n.spaceFavoriteAdd,
        favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        () => MeSpaceGroupActions(ref).setFavorite(context, _row, on: !favorite),
      ),
      act('review', l10n.mySpacesReview, Icons.star_outline_rounded, _review),
      act('group', l10n.meGroupMove, Icons.drive_file_move_outlined, widget.onMoveToGroup),
      if (widget.move case (:final up, :final down)) ...[
        act('up', l10n.spaceMoveUp, Icons.arrow_upward_rounded, up ?? nothing, not: up == null ? l10n.spaceMoveFirst : null),
        act(
          'down',
          l10n.spaceMoveDown,
          Icons.arrow_downward_rounded,
          down ?? nothing,
          not: down == null ? l10n.spaceMoveLast : null,
        ),
      ],
    ];
  }

  /// The person's own stars for the place: a choice of its own, never the heart.
  Future<void> _review() async {
    final l10n = context.l10n, key = 'my-space-review-${_row.key}', now = widget.prefs.ratings[_row.key];
    final chosen = await MeChoiceSheet.show<int?>(
      context,
      title: l10n.mySpacesReview,
      entries: [
        for (var n = 5; n >= 1; n--)
          MeMenuEntry(key: ValueKey('$key-$n'), value: n, checked: n == now, child: SpaceStars(n)),
        MeMenuEntry(
          key: ValueKey('$key-clear'),
          value: null,
          checked: now == null,
          child: Text(l10n.spaceRatingClear),
        ),
      ],
    );
    if (chosen == null || !mounted) return;
    await ref.read(spacePrefsProvider.notifier).rate(_row.key, chosen.$1);
  }
}

/// Where the person stands at [entry], in the words they would use. A membership its server confirmed is said as one word;
/// one that could not be confirmed, or not lately, says so instead.
String placeStanding(AppLocalizations l10n, PersonalSpaceEntry entry) {
  final ref = entry.ref, confirmed = ref.freshness == RefFreshness.local;
  return [
    switch (ref.status) {
      RefStatus.active when confirmed => l10n.mePlaceMember,
      RefStatus.pending when confirmed => l10n.mePlaceRequestSent,
      _ => PersonalRefsSection.standing(l10n, ref),
    },
    if (ref.isDefault) l10n.meRefDefault,
    if (entry.isTest) l10n.mySpacesTestSpace,
  ].join(' · ');
}

/// Goes into [space]; Me remembers when.
void openMySpace(WidgetRef ref, BuildContext context, Workspace space) {
  // The "recently used" order remembers when I went in.
  unawaited(
    ref
        .read(spacePrefsProvider.notifier)
        .touch(spaceRowKeyOf(space), ref.read(clockProvider).now()),
  );
  unawaited(enterSpace(context, ref, space));
}

/// The stars the person gave a place.
class _Stars extends StatelessWidget {
  const _Stars({required this.stars});

  final int stars;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: MeSpace.hair,
    children: [
      const Icon(Icons.star_rounded, size: MeSpace.s4, color: MeTokens.star),
      Text(
        '$stars',
        semanticsLabel: context.l10n.mySpacesReviewed(stars),
        style: Theme.of(context).textTheme.labelMedium,
      ),
    ],
  );
}

/// The test side of a business, a line of its entry: the way in, or why there is none.
class _TestSide extends ConsumerWidget implements MeEntryControl {
  const _TestSide({required this.entry});

  final PersonalSpaceEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, id = entry.ref.networkId, local = entry.local;
    return Align(
      key: ValueKey('my-space-test-$id'),
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: entry.action == PersonalSpaceAction.open && local != null
          ? TapRoom(
              child: TextButton(
                key: ValueKey('my-space-open-$id'),
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.standard,
                ),
                onPressed: () => openMySpace(ref, context, local),
                child: Text(l10n.mySpacesOpenTest),
              ),
            )
          : Text(placeStanding(l10n, entry), key: ValueKey('my-space-state-$id')),
    );
  }
}
