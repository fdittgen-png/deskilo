// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a storage place stands: a room, a floor, a table or a site of the floor plan. It is a word about the address and moves
// no goods. A place that says nothing itself is where the place around it stands, and that is said under the field.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/places/plan_places.dart';
import '../../../core/places/plan_places_provider.dart';
import '../../../core/text/collation.dart';
import '../../../core/ui/place_choice/place_choice_field.dart';
import '../../../core/ui/place_choice/place_tree.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/stock_config.dart';

/// Where a storage place stands, in words; a place that is not open to the reader is said without its name.
String stockStandingText(AppLocalizations l10n, StockPlaceStanding standing) =>
    standing.place == null ? l10n.stockPlaceStandsHidden : standing.path;

/// The field of the storage place editor for where it stands.
class StockPlaceStandsField extends ConsumerWidget {
  const StockPlaceStandsField({
    required this.name,
    required this.chosen,
    required this.hidden,
    required this.root,
    required this.around,
    required this.onChanged,
    super.key,
  });

  /// The name typed in the form: a place of the plan with the same one is offered.
  final TextEditingController name;
  final PlaceRef? chosen;

  /// Whether the place keeps a link to a place that is not open to this member.
  final bool hidden;

  /// Whether the place is inside no other: only then it may stand at a whole site.
  final bool root;

  /// Where the place around it stands.
  final StockPlaceStanding? around;

  /// Gives the place chosen, or null for none.
  final ValueChanged<PlaceRef?> onChanged;

  /// The kinds of place the form offers.
  Set<PlaceKind> get _kinds => {
    if (root) PlaceKind.site,
    PlaceKind.level,
    PlaceKind.office,
    PlaceKind.desk,
    PlaceKind.seat,
  };

  /// The one place of [plan] that is called [typed]; null where there is none or more than one, and where the storage place
  /// is there already with the place around it.
  PlanPlace? _sameName(PlanPlaces plan, String typed) {
    final wanted = foldForSearch(typed.trim());
    if (wanted.isEmpty) return null;
    final same = [
      for (final p in plan.all)
        if (_kinds.contains(p.kind) && foldForSearch(p.name.trim()) == wanted) p,
    ];
    return same.length == 1 && same.single.ref != around?.place ? same.single : null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final open = chosen == null && !hidden;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlaceChoiceField(
          look: const PlaceLineLook(keyPrefix: 'stock-place-stands'),
          label: l10n.stockPlaceStands,
          kinds: _kinds,
          chosen: chosen,
          noneLabel: l10n.stockPlaceStandsNone,
          unchosenText: hidden ? l10n.stockPlaceStandsHidden : null,
          problemKey: 'stands_id',
          retryKey: const ValueKey('stock-place-stands-retry'),
          hiddenWhenEmpty: true,
          onChanged: (p) => onChanged(p?.ref),
        ),
        if (open)
          if (around case final around?)
            Text(
              l10n.stockPlaceStandsTaken(stockStandingText(l10n, around)),
              key: const ValueKey('stock-place-stands-taken'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        if (open)
          if (ref.watch(planPlacesProvider) case AsyncData(value: final plan))
            ValueListenableBuilder(
              valueListenable: name,
              builder: (context, typed, _) => switch (_sameName(plan, typed.text)) {
                final same? => Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const ValueKey('stock-place-stands-suggest'),
                    icon: const Icon(Icons.place_outlined),
                    label: Text(l10n.stockPlaceStandsSuggest(plan.fullPath(same))),
                    onPressed: () => onChanged(same.ref),
                  ),
                ),
                null => const SizedBox.shrink(),
              },
            ),
      ],
    );
  }
}
