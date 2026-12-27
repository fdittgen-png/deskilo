// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is rented out: a whole site, a floor, or an office, a table or a seat on it. One field that opens the plan's tree
// under itself: the places with a price, and those without one when they are asked for.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/places/place_choice.dart';
import '../../../../core/places/plan_places.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/picked_field.dart';
import '../../../../core/ui/place_choice/place_tree.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/domain/space_rental.dart';
import '../../../money/providers/space_rental_providers.dart';
import '../../domain/rent_out_places.dart';
import '../../providers/rent_out_places_provider.dart';

/// What was chosen to rent out, by the name the form shows: a [place], or a whole [site].
typedef RentOutTarget = ({String name, RentalPlace? place, RentalSite? site});

/// The field of the place, [value] being the one chosen among those of [workspaceId].
class RentOutPlaceField extends StatefulWidget {
  const RentOutPlaceField({
    required this.workspaceId,
    required this.value,
    required this.fieldKey,
    required this.onChanged,
    super.key,
  });

  final String workspaceId;
  final RentOutTarget? value;

  /// The key the form reports this field's problem under.
  final String fieldKey;

  /// Gives what was chosen; null when a place that left the plan was taken off.
  final ValueChanged<RentOutTarget?> onChanged;

  @override
  State<RentOutPlaceField> createState() => _RentOutPlaceFieldState();
}

class _RentOutPlaceFieldState extends State<RentOutPlaceField> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PickedField(
        controlKey: 'space-rent-out-place',
        label: context.l10n.spaceRentalPlaceToRent,
        text: widget.value?.name ?? '',
        icon: _open ? Icons.expand_less : Icons.expand_more,
        fieldKey: widget.fieldKey,
        onPick: () => setState(() => _open = !_open),
      ),
      if (_open)
        _PlacesToRent(
          workspaceId: widget.workspaceId,
          selected: widget.value,
          onChosen: (target) {
            setState(() => _open = false);
            widget.onChanged(target);
          },
        ),
    ],
  );
}

/// The tree under the field with the prices, read when it is opened.
class _PlacesToRent extends ConsumerStatefulWidget {
  const _PlacesToRent({required this.workspaceId, required this.selected, required this.onChosen});

  final String workspaceId;
  final RentOutTarget? selected;
  final ValueChanged<RentOutTarget?> onChosen;

  @override
  ConsumerState<_PlacesToRent> createState() => _PlacesToRentState();
}

class _PlacesToRentState extends ConsumerState<_PlacesToRent> {
  bool _unpriced = false;

  /// What the record of the rental keeps of the chosen place.
  PlaceRef? get _chosen => switch (widget.selected) {
    (:final site?, name: _, place: _) => (kind: PlaceKind.site.name, id: site.id),
    (:final place?, name: _, site: _) => (kind: place.kind.name, id: place.id),
    _ => null,
  };

  /// What the form rents when [ref] was tapped: a whole site by the words for it, a place by its path; null where it is no
  /// longer among [all].
  RentOutTarget? _targetOf(AppLocalizations l10n, RentOutPlaces all, PlaceRef ref) {
    final tapped = all.plan[ref];
    if (tapped == null) return null;
    if (all.siteAt(tapped) case final site?) {
      return (name: '${l10n.spaceRentalWholeSite} · ${site.name}', place: null, site: site);
    }
    final rented = all.places.where((p) => p.place.id == ref.id).firstOrNull;
    return rented == null ? null : (name: rented.path, place: rented.place, site: null);
  }

  /// What stands behind [place]: that all of it is rented, and that it has no price.
  String? _note(AppLocalizations l10n, RentOutPlaces all, PlanPlace place) {
    final words = [
      if (all.siteAt(place) != null) l10n.spaceRentalWholeSite,
      if (place.kind == PlaceKind.level) l10n.spaceRentalWholeFloor,
      if (!all.hasPrice(place)) l10n.spaceRentalWithoutPrice,
    ];
    return words.isEmpty ? null : words.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final provider = rentOutPlacesProvider(widget.workspaceId);
    return AsyncReadBody<RentOutPlaces>.part(
      value: ref.watch(provider),
      onRetry: () => ref
        ..invalidate(spaceRentalLinesProvider(widget.workspaceId))
        ..invalidate(spaceRentalFallbacksProvider(widget.workspaceId))
        ..invalidate(provider),
      retryKey: const ValueKey('rent-out-places-retry'),
      data: (all) => _tree(context.l10n, all),
    );
  }

  /// The tree of [all], with the switch that shows the places without a price while some have one.
  Widget _tree(AppLocalizations l10n, RentOutPlaces all) {
    final hasPriced = all.priced.isNotEmpty;
    final hasUnpriced = all.places.any((p) => !all.priced.contains(p.place.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlaceTree(
          choice: PlaceChoice(
            plan: all.plan,
            kinds: {if (all.sites.isNotEmpty) PlaceKind.site, PlaceKind.level, PlaceKind.office, PlaceKind.desk, PlaceKind.seat},
            chosen: [?_chosen],
            // where nothing has a price yet, the places without one are all there is to show
            offers: (p) =>
                (p.kind != PlaceKind.site || all.siteAt(p) != null) && (_unpriced || !hasPriced || all.hasPrice(p)),
          ),
          several: false,
          look: PlaceLineLook(
            keyPrefix: 'rent-out-place',
            keyOf: (p) => p.kind == PlaceKind.site ? 'rent-out-site-${p.id}' : 'rent-out-place-${p.id}',
            note: (p) => _note(l10n, all, p),
            nameOf: (_) => widget.selected?.name,
          ),
          onTapped: (ref) => widget.onChosen(_targetOf(l10n, all, ref)),
        ),
        if (hasPriced && hasUnpriced)
          AppSwitchRow(
            key: const ValueKey('rent-out-show-unpriced'),
            title: l10n.spaceRentalShowUnpriced,
            value: _unpriced,
            onChanged: (on) => setState(() => _unpriced = on),
          ),
      ],
    );
  }
}
