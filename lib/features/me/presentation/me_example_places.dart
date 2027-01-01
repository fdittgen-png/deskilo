// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Under my places, the made-up businesses this server shows to everybody: each opens like a place, through its owner's eyes or a
// member's, and nothing can be changed there. They are nobody's places, so no count of mine has them in it, no group of mine takes one,
// and booking is not offered. Folded away, they stay so on this device.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/looking_around/look_begin.dart';
import '../../../core/text/collation.dart' show foldForSearch;
import '../../../core/ui/kit/progress_mark.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../workspace/presentation/widgets/workspace_avatar.dart';
import '../providers/space_prefs_provider.dart';
import 'me_spaces_chrome.dart';

/// An example and the story it belongs to.
typedef ExamplePlace = ({LookScenario scenario, LookBusiness business});

/// The businesses of [offer] whose name has the words of [query] in it, in the order the server gives.
List<ExamplePlace> examplePlaces(LookOffer? offer, {String query = ''}) {
  final words = foldForSearch(query.trim());
  return [
    for (final scenario in offer?.scenarios ?? const <LookScenario>[])
      for (final business in scenario.businesses)
        if (business.sights.isNotEmpty && foldForSearch(business.name).contains(words)) (scenario: scenario, business: business),
  ];
}

class MeExamplePlaces extends ConsumerStatefulWidget {
  const MeExamplePlaces({super.key, required this.places, this.beside = false});

  final List<ExamplePlace> places;

  /// Whether they stand in columns where there is room for two, as the person's own places do.
  final bool beside;

  /// The id under which the group is folded; no group of a person can have it, theirs are made up of other signs.
  static const groupId = 'examples';

  static Key placeKey(String business) => ValueKey('me-example-$business');
  static Key openKey(String business, LookSight sight) => ValueKey('me-example-$business-${sight.name}');

  @override
  ConsumerState<MeExamplePlaces> createState() => _MeExamplePlacesState();
}

class _MeExamplePlacesState extends ConsumerState<MeExamplePlaces> {
  /// The business whose visit begins.
  String? _entering;

  /// Why the visit last asked for did not begin, said at its business.
  ({String business, String why})? _refused;

  Future<void> _open(ExamplePlace place, LookSight sight) async {
    if (_entering != null) return;
    setState(() {
      _entering = place.business.id;
      _refused = null;
    });
    final router = GoRouter.maybeOf(context), here = router?.state.uri;
    final why = await beginLook(
      ref,
      place.scenario,
      place.business,
      sight,
      from: LookFrom.places,
      still: () => router?.state.uri == here, // another tab of Me keeps this one alive
    );
    if (!mounted) return;
    setState(() {
      _entering = null;
      if (why != null) _refused = (business: place.business.id, why: why);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final folded = ref.watch(spacePrefsProvider).value?.folded.contains(MeExamplePlaces.groupId) ?? false;
    final entries = [for (final place in widget.places) _place(context, place)];
    return Column(
      key: const ValueKey('me-examples'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeGroupHeader(
          id: MeExamplePlaces.groupId,
          title: l10n.meExamplesTitle,
          count: entries.length,
          folded: folded,
          own: false,
          onToggle: () => unawaited(ref.read(spacePrefsProvider.notifier).toggleFolded(MeExamplePlaces.groupId)),
          onRename: () {},
          onDelete: () {},
        ),
        if (!folded)
          if (widget.beside) MeColumns(least: MeColumns.wide, children: entries) else ...entries,
      ],
    );
  }

  Widget _place(BuildContext context, ExamplePlace place) {
    final l10n = context.l10n, tokens = MeTokens.of(context);
    final (:scenario, :business) = place;
    final day = ref.watch(personalFormatProvider).dates(DateShape.date).format(business.today);
    final first = business.sights.containsKey(LookSight.owner) ? LookSight.owner : LookSight.member;
    final words = first == LookSight.owner ? l10n.lookAsOwner : l10n.lookAsMember;
    VoidCallback? go(LookSight sight) => _entering == null ? () => unawaited(_open(place, sight)) : null;
    return MeEntry(
      key: MeExamplePlaces.placeKey(business.id),
      title: business.name,
      corner: _entering == business.id ? const ProgressMark() : null,
      hue: tokens.sourceHueOf(business.id),
      face: BusinessFace(id: business.id, name: business.name, here: false),
      lines: [
        Text([l10n.lookBarOn(day), scenario.name.of(Localizations.localeOf(context).languageCode)].join(' · ')),
        if (first == LookSight.owner && business.sights.containsKey(LookSight.member))
          MeLineAct(
            l10n.lookAsMember,
            said: l10n.lookWhere(business.name, l10n.lookAsMember),
            key: MeExamplePlaces.openKey(business.id, LookSight.member),
            onPressed: go(LookSight.member),
          ),
        if (_refused case (business: final at, :final why) when at == business.id)
          Semantics(
            liveRegion: true,
            child: Text(why, key: const ValueKey('me-example-refused'), style: TextStyle(color: tokens.states.danger)),
          ),
      ],
      button: FilledButton.tonal(
        key: MeExamplePlaces.openKey(business.id, first),
        onPressed: go(first),
        child: Text(words, semanticsLabel: l10n.lookWhere(business.name, words)),
      ),
      buttonOpens: true,
      onTap: go(first),
    );
  }
}
