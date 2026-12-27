// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places of a business as its plan shows them: the sites, their floors, the rooms on a floor, the tables in a room and
// the seats at a table. A plain list any form can read; it knows nothing of prices, bookings or drawings.
import 'package:meta/meta.dart';

/// What kind of place a place is, by the name the server gives it; [unknown] for a kind this app does not know.
enum PlaceKind {
  site,
  level,
  office,
  desk,
  seat,
  unknown;

  /// The kind [wire] names, or [unknown].
  static PlaceKind of(String wire) =>
      values.firstWhere((k) => k.name == wire, orElse: () => unknown);
}

/// Which place is meant: its kind as the server names it, and its id. A record keeps its places this way.
typedef PlaceRef = ({String kind, String id});

/// One place of the plan.
@immutable
class PlanPlace {
  const PlanPlace({
    required this.kind,
    required this.id,
    required this.name,
    required this.path,
    this.parent,
    this.isMeetingRoom = false,
  });

  final PlaceKind kind;
  final String id;
  final String name;

  /// The name with what it stands on before it, from the floor on: "Ground floor › Studio". A site's is its name.
  final String path;

  /// Whether this is a meeting room, which the plan keeps as a seat of its own kind; a chair and a parking space are none.
  final bool isMeetingRoom;

  /// The place this one is part of; null for a site, and for a floor of a business without sites.
  final PlaceRef? parent;

  /// This place as a record keeps it.
  PlaceRef get ref => (kind: kind.name, id: id);
}

/// Every place of a business, each before what is part of it.
class PlanPlaces {
  /// The places [all], in the order they are shown in.
  PlanPlaces(Iterable<PlanPlace> all) : all = List.unmodifiable(all) {
    for (final p in this.all) {
      _byRef[p.ref] = p;
    }
    for (final p in this.all) {
      (_inside[_byRef[p.parent]?.ref] ??= []).add(p);
    }
  }

  /// What stands between a place and the one it is part of in a path.
  static const pathMark = ' › ';

  final List<PlanPlace> all;
  final _byRef = <PlaceRef, PlanPlace>{};
  final _inside = <PlaceRef?, List<PlanPlace>>{};

  /// The place [ref] means; null when it is not on the plan (any more).
  PlanPlace? operator [](PlaceRef? ref) => _byRef[ref];

  /// The places directly in [place]; with null those that are part of no other.
  List<PlanPlace> inside(PlanPlace? place) => _inside[place?.ref] ?? const [];

  /// What [place] is part of, the nearest first.
  Iterable<PlanPlace> above(PlanPlace place) sync* {
    for (var up = this[place.parent]; up != null; up = this[up.parent]) {
      yield up;
    }
  }

  /// The sites of the business.
  late final List<PlanPlace> sites = [
    for (final p in all)
      if (p.kind == PlaceKind.site) p,
  ];

  /// The path of [place], with its site before it where the business has several: two sites may each have a ground floor.
  String fullPath(PlanPlace place) {
    if (sites.length < 2 || place.kind == PlaceKind.site) return place.path;
    final top = above(place).lastOrNull;
    return top == null ? place.path : '${top.name}$pathMark${place.path}';
  }
}
