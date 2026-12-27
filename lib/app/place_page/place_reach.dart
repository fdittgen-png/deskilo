// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which places a use of a place counts: the place itself, what lies in it, and what it is part of, with the name of the place
// a use from above is made for.
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/places/plan_places.dart';
import '../../core/places/plan_places_provider.dart';
import '../desk_calendar/desk_calendar.dart' show PlaceScope;

/// A place on the plan, with what lies in it and around it.
class PlaceReach {
  PlaceReach(PlanPlaces plan, PlanPlace place) : _above = plan.above(place).toList(), _scope = PlaceScope(plan, place);

  final List<PlanPlace> _above;
  final PlaceScope _scope;

  /// Whether [id] is the place or lies in it.
  bool holds(String? id) => id != null && _scope.inside.contains(id);

  /// Whether what is made for [id] takes in the place, a part of it, or all of what it is part of.
  bool meets(String? id) => id != null && _scope.meets(id);

  /// The nearest of [ids] that the place is part of; null where one of them is the place or lies in it.
  PlanPlace? around(Iterable<String?> ids) =>
      ids.any(holds) ? null : _above.where((up) => ids.contains(up.id)).firstOrNull;
}

/// The place [place] with its reach; null when it is not on the plan of this person.
Future<PlaceReach?> placeReachOf(Ref ref, PlaceRef place) async {
  final plan = await ref.watch(planPlacesProvider.future);
  final at = plan[place];
  return at == null ? null : PlaceReach(plan, at);
}

/// [text], with the name of the place it is made for where that lies above.
String saidAround(BuildContext context, String text, PlanPlace? above) =>
    above == null ? text : context.l10n.placeUseAround(text, above.name);
