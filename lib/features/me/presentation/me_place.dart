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
import '../../../core/i18n/country_names.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/storage/space_prefs_store.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/kit/row_menu.dart';
import '../../../core/ui/me_kit/me_business_date.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_menu.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/presentation/business_kind_names.dart';
import '../../workspace/presentation/member_labels.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
import '../../workspace/providers/my_business_kind_providers.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/personal_spaces_view.dart';
import '../domain/personal_workspace_refs.dart';
import '../domain/space_pairs.dart';
import '../providers/me_providers.dart';
import '../providers/space_attention_provider.dart';
import '../providers/space_prefs_provider.dart';
import 'ending_acts.dart';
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
    this.where = false,
    this.move,
    this.onMoveToGroup,
  });

  final PersonalSpaceRow row;

  /// Whether it says on which server it lives: as soon as the person's places live on more than one.
  final bool hosted;

  /// Whether it says in which country it is and what it counts in: a house of an organisation does, and every place of a
  /// person whose places differ in it.
  final bool where;

  /// The person's layout as the page read it (never a default).
  final SpacePrefs prefs;

  /// Null where the places follow a sort and not the hand.
  final PersonalSpaceMove? move;

  /// Null for a house, which stays with its organisation.
  final VoidCallback? onMoveToGroup;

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
    final test = _row.testSide, stars = widget.prefs.ratings[_row.key], place = main.local;
    final memberships = ref.watch(myMembershipsProvider).value ?? const <Member>[]; // empty-ok: "Member" until the role is read
    Member? mine(Workspace? place) => memberships.where((m) => m.workspaceId == place?.id).firstOrNull;
    final kind = ref.watch(myBusinessKindsProvider).value?[place?.id];
    final waiting = ref.watch(spaceAttentionCountsProvider.select((counts) => counts[place?.id] ?? 0));
    return RowMenu(
      key: _menu,
      keyPrefix: 'my-space',
      actions: _acts(l10n, mine),
      button: RowMenuButton.none,
      // a press picks the place up to carry it onto a group
      pressed: false,
      child: MeEntry(
        key: ValueKey('my-space-$id'),
        title: name,
        hue: hue,
        standing: switch (main.ref.status) {
          RefStatus.pending => MeStanding.waiting,
          RefStatus.paused || RefStatus.exited => MeStanding.past,
          _ => MeStanding.settled,
        },
        face: BusinessFace(id: id, name: name, here: main.ref.hostedHere),
        corner: stars == null && waiting == 0
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                spacing: MeSpace.s2,
                children: [
                  if (waiting > 0) PlaceWaiting(key: ValueKey('my-space-waiting-$id'), waiting),
                  if (stars != null) _Stars(stars: stars),
                ],
              ),
        lines: [
          Text(
            [
              _placeStanding(l10n, main, mine(place)),
              if (kind != null) businessKindLabel(l10n, kind) ?? kind,
            ].join(' · '),
            key: ValueKey('my-space-state-$id'),
            style: main.ref.freshness == RefFreshness.unavailable
                ? TextStyle(color: MeTokens.of(context).states.warning)
                : null,
          ),
          ..._dateThere(l10n, id, place),
          if (widget.where && place != null)
            if (countryAndCurrency(l10n, countryCode: place.countryCode, currencyCode: place.currencyCode) case final where
                when where.isNotEmpty)
              Text(where, key: ValueKey('my-space-where-$id')),
          if (widget.hosted)
            Text(
              main.host == PersonalSpaceHost.here ? l10n.mySpacesHostHere : l10n.mySpacesHostElsewhere,
              key: ValueKey('my-space-host-$id'),
            ),
          if (test != null) _TestSide(entry: test, member: mine(test.local)),
        ],
        // with large words in a narrow window the button stands under the sign for more
        button: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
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
    );
  }

  /// The line with the date of [place] where it stands on a chosen one; no line for every other place.
  List<Widget> _dateThere(AppLocalizations l10n, String id, Workspace? place) => [
    if (businessDateWords(ref, l10n, ref.watch(personalFormatProvider), place?.id ?? '') case final there?)
      Text(there, key: ValueKey('my-space-date-$id')),
  ];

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

  /// What the person keeps about this place, and the way to leave it.
  List<RowAction> _acts(AppLocalizations l10n, Member? Function(Workspace? place) mine) {
    final key = _row.key, favorite = _row.favoriteIn(widget.prefs), name = _row.main.ref.label ?? l10n.meRefUnnamed;
    RowAction act(
      String id,
      String label,
      IconData icon,
      FutureOr<void> Function() onSelected, {
      String? not,
      bool ends = false,
    }) =>
        // recorder-key-exempt: the RowMenu keys this entry <keyPrefix>-<id>
        RowAction(id: '$id-$key', label: label, icon: icon, onSelected: onSelected, disabledReason: not, destructive: ends);
    void nothing() {}
    RowAction leave(PersonalSpaceEntry side, Workspace place) {
      final owner = mine(place)?.isOwner ?? false;
      return act(
        side.isTest ? 'leave-test' : 'leave',
        side.isTest ? l10n.meLeaveTestPlace(_row.sides.length, name) : l10n.meLeavePlace(_row.sides.length, name),
        Icons.logout_rounded,
        () => EndingActs(ref).leave(context, id: place.id, name: name, isOwner: owner),
        not: owner ? l10n.meLeaveOwner : null,
        ends: true,
      );
    }

    return [
      act(
        'favorite',
        favorite ? l10n.spaceFavoriteRemove : l10n.spaceFavoriteAdd,
        favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        () => MeSpaceGroupActions(ref).setFavorite(context, _row, on: !favorite),
      ),
      act('review', l10n.mySpacesReview, Icons.star_outline_rounded, _review),
      if (widget.onMoveToGroup case final move?) act('group', l10n.meGroupMove, Icons.drive_file_move_outlined, move),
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
      for (final side in _row.sides)
        if (side.local case final place? when side.ref.status == RefStatus.active) leave(side, place),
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

/// Where the person stands at [entry], in the words they would use. A membership its server confirmed is said as one word,
/// their role there once [member] is read; one that could not be confirmed, or not lately, says so instead.
String _placeStanding(AppLocalizations l10n, PersonalSpaceEntry entry, Member? member) {
  final ref = entry.ref, confirmed = ref.freshness == RefFreshness.local;
  return [
    switch (ref.status) {
      RefStatus.active when confirmed => member == null ? l10n.mePlaceMember : memberRoleLabel(l10n, member),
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
        .touch(spaceRowKeyOf(space), ref.read(realClockProvider).now()),
  );
  unawaited(enterSpace(context, ref, space));
}

/// How much waits at a place, so the number on the app's own icon can be traced to the business it comes from.
class PlaceWaiting extends StatelessWidget {
  const PlaceWaiting(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.meSpaceNotifications(count),
    excludeSemantics: true,
    child: Badge.count(count: count, maxCount: 99),
  );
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
  const _TestSide({required this.entry, required this.member});

  final PersonalSpaceEntry entry;

  /// The person's membership of the test side, once it is read.
  final Member? member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, id = entry.ref.networkId, local = entry.local;
    final waiting = ref.watch(spaceAttentionCountsProvider.select((counts) => counts[local?.id] ?? 0));
    final there = businessDateWords(ref, l10n, ref.watch(personalFormatProvider), local?.id ?? '');
    return Align(
      key: ValueKey('my-space-test-$id'),
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: entry.action == PersonalSpaceAction.open && local != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              spacing: MeSpace.s2,
              children: [
                Flexible(
                  child: MeLineAct(
                    l10n.mySpacesOpenTest,
                    key: ValueKey('my-space-open-$id'),
                    onPressed: () => openMySpace(ref, context, local),
                  ),
                ),
                if (there != null) Flexible(child: Text(there, key: ValueKey('my-space-date-$id'))),
                if (waiting > 0) PlaceWaiting(key: ValueKey('my-space-waiting-$id'), waiting),
              ],
            )
          : Text(_placeStanding(l10n, entry, member), key: ValueKey('my-space-state-$id')),
    );
  }
}
