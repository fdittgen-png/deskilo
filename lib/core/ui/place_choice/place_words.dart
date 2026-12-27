// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a place is said wherever one is chosen: the everyday word of its kind, and its path.
import '../../../l10n/app_localizations.dart';
import '../../places/plan_places.dart';

/// The word for [kind]; empty for a kind this app does not know.
String _placeKindWord(AppLocalizations l10n, PlaceKind kind) => switch (kind) {
  PlaceKind.site => l10n.stockPlaceKindSite,
  PlaceKind.level => l10n.placeKindFloor,
  PlaceKind.office => l10n.placeKindRoom,
  PlaceKind.desk => l10n.decorTable,
  PlaceKind.seat => l10n.placeKindSeat,
  PlaceKind.unknown => '',
};

/// The word for what [place] is: its kind, and a meeting room by its own word.
String placeWord(AppLocalizations l10n, PlanPlace place) =>
    place.isMeetingRoom ? l10n.reserveMeetingRoom : _placeKindWord(l10n, place.kind);

/// The place [ref] by its full path on [plan]. One that left the plan is said by [name], or by its kind where the record
/// kept no name, with the words that it is gone.
String placeText(AppLocalizations l10n, PlanPlaces plan, PlaceRef ref, {String? name}) {
  if (plan[ref] case final place?) return plan.fullPath(place);
  final said = goneName(l10n, ref, name: name);
  return said.isEmpty ? l10n.placeOffPlan : l10n.labelWithValue(said, l10n.placeOffPlan);
}

/// What a place that left the plan is called: its [name] in the record, or its kind.
String goneName(AppLocalizations l10n, PlaceRef ref, {String? name}) =>
    name != null && name.isNotEmpty ? name : _placeKindWord(l10n, PlaceKind.of(ref.kind));
