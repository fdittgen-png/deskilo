// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places of a business and their bookings, without a widget: what the
// filter keeps and the places a board has a row for. Dates here are
// business-calendar dates (date-only values); instants come from the
// business's calendar, never the device's.
import '../../core/places/plan_places.dart';
import '../../features/plan/domain/floor_plan.dart';
import '../../features/plan/domain/seat.dart';
import '../../features/reservations/domain/reservation.dart';

/// The days that are read: [from] to [to], half-open, date-only.
typedef DeskSpan = ({DateTime from, DateTime to});

/// What the places are narrowed by. A null field keeps everything.
class DeskFilter {
  const DeskFilter({this.levelId, this.kind, this.memberId, this.status, this.place});

  final String? levelId;
  final ResourceKind? kind;
  final String? memberId;
  final ReservationStatus? status;

  /// One place, with what lies in it and what takes it along.
  final PlaceRef? place;

  /// This filter on [p] alone, or on every place.
  DeskFilter withPlace(PlaceRef? p) =>
      DeskFilter(levelId: levelId, kind: kind, memberId: memberId, status: status, place: p);

  DeskFilter withLevel(String? id) =>
      DeskFilter(levelId: id, kind: kind, memberId: memberId, status: status, place: place);
  DeskFilter withKind(ResourceKind? k) =>
      DeskFilter(levelId: levelId, kind: k, memberId: memberId, status: status, place: place);
  DeskFilter withMember(String? id) =>
      DeskFilter(levelId: levelId, kind: kind, memberId: id, status: status, place: place);
  DeskFilter withStatus(ReservationStatus? s) =>
      DeskFilter(levelId: levelId, kind: kind, memberId: memberId, status: s, place: place);
}

/// One place of the plan with the ids of the places in it, itself among them, and of those it is part of.
class PlaceScope {
  PlaceScope(PlanPlaces plan, this.place)
    : inside = _in(plan, place).toSet(),
      around = {for (final up in plan.above(place)) up.id};

  final PlanPlace place;
  final Set<String> inside;
  final Set<String> around;

  /// The ids of [place] and of everything in it.
  static Iterable<String> _in(PlanPlaces plan, PlanPlace place) sync* {
    yield place.id;
    for (final part in plan.inside(place)) {
      yield* _in(plan, part);
    }
  }

  /// Whether a booking of [target] has the place, a part of it, or all of what it is part of.
  bool meets(String target) => inside.contains(target) || around.contains(target);
}

/// What a booking is booked on: its seat, desk, office or level.
String bookingTargetId(Reservation r) =>
    r.seatId ?? r.deskId ?? r.officeId ?? r.levelId ?? '';

/// What a place is, for the filters and the rows.
typedef DeskPlaceFacts = ({
  Map<String, String> levelOf,
  Map<String, ResourceKind> kindOf,
});

/// The bookings [filter] keeps among [all], those overlapping the instants
/// [from] to [to] (half-open), earliest first. Without a state chosen a
/// booking that held its place counts (reserved, checked in, completed); a
/// state chosen shows exactly that state.
///
/// One list serves the grid and the table, so they cannot disagree. [scope] is the place [filter] names, on the plan.
List<Reservation> deskBookingsIn(
  Iterable<Reservation> all,
  DeskFilter filter, {
  required DateTime from,
  required DateTime to,
  required DeskPlaceFacts facts,
  PlaceScope? scope,
}) {
  final seen = <String>{};
  final out = <Reservation>[];
  for (final r in all) {
    if (!seen.add(r.id)) continue;
    if (!(r.startsAt.isBefore(to) && r.endsAt.isAfter(from))) continue;
    if (filter.status != null ? r.status != filter.status : !r.held) continue;
    if (filter.memberId != null && r.memberId != filter.memberId) continue;
    final target = bookingTargetId(r);
    if (scope != null && !scope.meets(target)) continue;
    final level = r.levelId ?? facts.levelOf[target];
    if (filter.levelId != null && level != filter.levelId) continue;
    // A booking of an office, a desk or a level is not one kind of place: it
    // stays while no kind is asked for.
    if (filter.kind != null && facts.kindOf[target] != filter.kind) continue;
    out.add(r);
  }
  return out..sort((a, b) {
    final c = a.startsAt.compareTo(b.startsAt);
    return c != 0 ? c : a.id.compareTo(b.id);
  });
}

/// One row of a places-down grid.
class DeskPlace {
  const DeskPlace({
    required this.id,
    required this.name,
    this.levelId,
    this.seat,
  });

  /// The seat, desk, office or level id a booking names.
  final String id;
  final String name;
  final String? levelId;

  /// The seat itself, when the row is one: only a seat is booked from a free
  /// cell.
  final Seat? seat;
}

/// The rows a grid draws for [bookings]: every seat of [plans] that passes the
/// level and kind filters (a free seat is a row to click), then a row for each
/// other place a booking names (an office, a desk, a level) so a booking is
/// drawn once, never repeated on every seat of its office.
///
/// #4847 -- rows are grouped by their level's id, in the plans' order: a
/// booked office stands with the seats of its level, not after every level
/// (where it opened a second group of the same name). A place whose level is
/// not among [plans] comes last. With a [scope] only its place and what lies in it have rows, and what is booked with it.
List<DeskPlace> deskPlaceRows({
  required List<FloorPlan> plans,
  required DeskFilter filter,
  required List<Reservation> bookings,
  required Map<String, String> names,
  required Map<String, String> levelOf,
  PlaceScope? scope,
}) {
  final seats = <String?, List<DeskPlace>>{};
  final taken = <String>{};
  for (final plan in plans) {
    if (filter.levelId != null && plan.levelId != filter.levelId) continue;
    final rows = seats.putIfAbsent(plan.levelId, () => []);
    // #4815 -- in the order a person reads them: 2 before 10, never the plan's drawing order
    for (final seat in [...plan.seats]..sort((a, b) => _naturalCompare(a.name, b.name))) {
      if (filter.kind != null && seat.resourceKind != filter.kind) continue;
      if (scope != null && !scope.inside.contains(seat.id)) continue;
      taken.add(seat.id);
      rows.add(
        DeskPlace(id: seat.id, name: seat.name, levelId: plan.levelId, seat: seat),
      );
    }
  }
  final others = <DeskPlace>[];
  // a room, a table or a floor is shown itself too: it may have no seat, and nobody may have booked it
  if (scope?.place case final own? when filter.kind == null && own.kind != PlaceKind.site && taken.add(own.id)) {
    final level = own.kind == PlaceKind.level ? own.id : levelOf[own.id];
    (seats[level] ?? others).insert(0, DeskPlace(id: own.id, name: own.name, levelId: level));
  }
  for (final r in bookings) {
    final id = bookingTargetId(r);
    if (id.isEmpty || !taken.add(id)) continue;
    final place = DeskPlace(
      id: id,
      name: names[id] ?? r.spaceLabel ?? '',
      levelId: r.levelId ?? levelOf[id],
    );
    (seats[place.levelId] ?? others).add(place);
  }
  return [for (final rows in seats.values) ...rows, ...others];
}

/// [a] before [b] as a person reads names: numbers by their value ("2" before "10"), the rest by its letters.
int _naturalCompare(String a, String b) {
  final parts = RegExp(r'\d+|\D+');
  final x = parts.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final y = parts.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final nx = int.tryParse(x[i]);
    final ny = int.tryParse(y[i]);
    final c = nx != null && ny != null ? nx.compareTo(ny) : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  return x.length.compareTo(y.length);
}
