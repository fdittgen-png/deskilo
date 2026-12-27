// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a lease covers and what its first amount comes to: its places, each for a time, the first periods that are paid, and
// why a place was refused.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/places/plan_places.dart';

/// One place a lease covers, from a day on and, where it leaves before the lease ends, until a day.
@immutable
class LeasePlace {
  const LeasePlace({required this.kind, required this.id, this.name = '', this.path = const [], this.from, this.to});

  /// Reads a place as the server lists it; one that left the plan has neither name nor path.
  factory LeasePlace.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'lease place');
    return LeasePlace(
      kind: r.string('kind'),
      id: r.string('id'),
      name: r.stringOr('name'),
      path: [for (final part in r.listOrAbsent('path')) '$part'],
      from: DateTime.tryParse(r.stringOr('from')),
      to: DateTime.tryParse(r.stringOr('to')),
    );
  }

  final String kind;
  final String id;
  final String name;

  /// The names from the site down to the place.
  final List<String> path;

  /// The first day it is covered; null in what is sent means from the start of the lease.
  final DateTime? from;

  /// The last day it is covered; null means until the lease ends.
  final DateTime? to;

  /// The place as the plan and the choice of places know it.
  PlaceRef get ref => (kind: kind, id: id);

  /// Whether the plan no longer has this place.
  bool get gone => path.isEmpty;

  /// The path in one text, as the choice of places writes it.
  String get pathText => path.join(PlanPlaces.pathMark);

  /// This place covered until [day].
  LeasePlace until(DateTime? day) => LeasePlace(kind: kind, id: id, name: name, path: path, from: from, to: day);

  /// This place covered from the start of its lease, whatever day that will be.
  LeasePlace fromTheStart() => LeasePlace(kind: kind, id: id, name: name, path: path, to: to);

  /// This place covered from [day] on.
  LeasePlace startingOn(DateTime day) => LeasePlace(kind: kind, id: id, name: name, path: path, from: day, to: to);

  /// What a save sends of it.
  Map<String, Object?> toPayload() => {
    'kind': kind,
    'id': id,
    if (from case final day?) 'from': isoDay(day),
    if (to case final day?) 'to': isoDay(day),
  };
}

/// [places] with each one that was added to a running lease covered from [earliest], or from the day after the last place it
/// takes the turn of has left: a floor taken in for one of its rooms, or a room kept of a floor. Both days of a period count,
/// so the two never share one. [had] tells what the lease covered before, [related] whether one place is part of another.
List<LeasePlace> leasePlacesInTurn(
  List<LeasePlace> places, {
  required DateTime earliest,
  required bool Function(LeasePlace place) had,
  required bool Function(PlaceRef a, PlaceRef b) related,
}) {
  DateTime begins(LeasePlace added) {
    var day = earliest;
    for (final left in places) {
      final last = left.to;
      if (last == null || last.isBefore(day) || !had(left) || !related(added.ref, left.ref)) continue;
      day = DateTime(last.year, last.month, last.day + 1);
    }
    return day;
  }

  return [
    for (final p in places)
      if (had(p) || p.to != null) p else p.startingOn(begins(p)),
  ];
}

/// One period that is paid: its first and its last day.
typedef LeasePeriod = ({DateTime from, DateTime to});

/// The first [count] periods of an amount paid every [everyMonths] months from [start] on. Each is counted from the start, as
/// the server plans them, so that the 31st comes back after a shorter month.
List<LeasePeriod> firstLeasePeriods(DateTime start, int everyMonths, {int count = 3}) {
  DateTime begin(int n) {
    final month = start.month + n * everyMonths;
    final lastDay = DateTime(start.year, month + 1, 0).day;
    return DateTime(start.year, month, start.day < lastDay ? start.day : lastDay);
  }

  return [
    for (var n = 0; n < count; n++)
      (from: begin(n), to: DateTime(begin(n + 1).year, begin(n + 1).month, begin(n + 1).day - 1)),
  ];
}

/// Why a place of a lease was refused.
enum LeasePlaceProblem { partOf, twice, covered, beforeStart, beforeFrom, unknown }

/// A refused place, with the names and the days the refusal carries.
typedef LeasePlaceRefusal = ({
  LeasePlaceProblem problem,
  String name,
  String other,
  String lease,
  DateTime? from,
  DateTime? to,
});

/// What the [detail] of a refused save says about a place; null when it is about something else.
LeasePlaceRefusal? leasePlaceRefusal(Object? detail) {
  final r = JsonReader.of(detail, context: 'lease refusal');
  if (!r.stringOr('field').startsWith('places')) return null;
  final problem = switch (r.stringOr('reason')) {
    'part_of' => LeasePlaceProblem.partOf,
    'twice' => LeasePlaceProblem.twice,
    'covered' => LeasePlaceProblem.covered,
    'before_start' => LeasePlaceProblem.beforeStart,
    'before_from' => LeasePlaceProblem.beforeFrom,
    'unknown' => LeasePlaceProblem.unknown,
    _ => null,
  };
  if (problem == null) return null;
  String nameIn(String key) => r.objectOrNull(key)?.stringOr('name') ?? '';
  return (
    problem: problem,
    name: nameIn('place').isEmpty ? r.stringOr('name') : nameIn('place'),
    other: nameIn('other'),
    lease: r.objectOrNull('lease')?.stringOr('premises') ?? '',
    from: DateTime.tryParse(r.stringOr(problem == LeasePlaceProblem.beforeStart ? 'starts_on' : 'from')),
    to: DateTime.tryParse(r.stringOr('to')),
  );
}
