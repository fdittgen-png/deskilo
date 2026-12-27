// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands on the places of a Demo business, out of its own stores: the classes of its timetable, the reservations of its
// class rooms and the bookings of its places. The lease of the premises reads it. Nobody is named: a class is its service, its
// room and its time, a booking its place and its time.
import 'package:timezone/timezone.dart' as tz;

import '../../features/plan/domain/seat.dart' show ResourceKind;
import '../../features/sessions/domain/session_room_reservations.dart' show RoomReservationState;
import '../places/plan_places.dart';
import 'data/demo_class_week.dart';
import 'data/demo_feature_gate.dart';
import 'data/demo_sessions.dart' show demoRoomsReservedOf;
import 'data/demo_workspace_domain.dart';
import 'demo_plan_places.dart';
import 'demo_spaces.dart';

/// One class or one booking with the place [at] it stands on; a booking has neither title nor room.
typedef DemoStanding = ({bool isClass, String title, String room, PlanPlace at, DateTime startsAt, DateTime endsAt});

/// A class that is given every week in a room [at] a place, until a last day where it has one.
typedef DemoWeeklyClass = ({
  String id,
  String title,
  String room,
  PlanPlace at,
  int weekday,
  int startMinute,
  DateTime? until,
  Iterable<DateTime> Function(DateTime from, DateTime until) dates,
});

/// How the places of the Demo business [_key] are used, as its stores have it when it is asked.
class DemoPlaceUse {
  DemoPlaceUse(this._space, this._key);

  final DemoSpaceParts _space;
  final DemoSpaceKey _key;

  DemoClassWeek get _week => demoClassesOf(_space.money);

  /// Whether [feature] is on in the business; what is off has nothing standing.
  bool _isOn(WorkspaceFeature feature) => DemoMoneyFunctions(_space.workspaces).isOn(feature, _key.id);

  /// Whether places are booked at all.
  bool get _booksPlaces => _isOn(WorkspaceFeature.placeBooking);

  /// The places somebody can book: a seat of a kind that is on, and a table, a room or a floor that is booked as a whole.
  List<PlaceRef> bookable() {
    if (!_booksPlaces) return const [];
    final plan = _space.floorPlan, whole = _isOn(WorkspaceFeature.levelBooking);
    bool kindIsOn(ResourceKind kind) => switch (kind) {
      ResourceKind.seat => true,
      ResourceKind.room => _isOn(WorkspaceFeature.meetingRooms),
      ResourceKind.parking => _isOn(WorkspaceFeature.parking),
    };
    return [
      for (final s in plan.seats)
        if (kindIsOn(s.resourceKind)) (kind: PlaceKind.seat.name, id: s.id),
      if (whole) ...[
        for (final d in plan.desks) if (d.bookableAsWhole) (kind: PlaceKind.desk.name, id: d.id),
        for (final o in plan.offices) if (o.bookableAsWhole) (kind: PlaceKind.office.name, id: o.id),
        for (final l in plan.levels) if (l.bookableAsWhole) (kind: PlaceKind.level.name, id: l.id),
      ],
    ];
  }

  /// The time in the Demo.
  DateTime get now => _space.money.clock();

  /// When [day] begins by the clock of the business.
  DateTime startOf(DateTime day) => tz.TZDateTime(_week.zone, day.year, day.month, day.day);

  /// The day of the business at [instant].
  DateTime dayOf(DateTime instant) {
    final wall = tz.TZDateTime.from(instant, _week.zone);
    return DateTime.utc(wall.year, wall.month, wall.day);
  }

  /// The class rooms that stand on a place of the plan, by their id.
  Future<Map<String, ({String name, PlanPlace at, bool retired})>> _rooms() async {
    if (!_isOn(WorkspaceFeature.sessions)) return const {};
    final plan = demoPlanPlaces(_space, _key);
    return {
      for (final r in await _week.rooms())
        if (plan[r.place] case final at?) r.id: (name: r.name, at: at, retired: r.retired),
    };
  }

  /// The names of the class rooms in use, each with its place.
  Future<List<({String name, PlanPlace at})>> rooms() async => [
    for (final r in (await _rooms()).values)
      if (!r.retired) (name: r.name, at: r.at),
  ]..sort((a, b) => a.name.compareTo(b.name));

  /// What stands anywhere in the business between two moments, earliest first. Without [to] the classes are those as far ahead
  /// as the business plans them: what is given after that is in [weekly].
  Future<List<DemoStanding>> between(DateTime from, DateTime? to) async {
    final rooms = await _rooms();
    bool meets(DateTime start, DateTime end) => end.isAfter(from) && (to == null || start.isBefore(to));
    return [
      if (rooms.isNotEmpty) ...[
        for (final c in await _week.given.sessions(
          _key.id,
          // one that began the day before may still be going on
          from: from.subtract(const Duration(days: 1)),
          to: to ?? now.add(Duration(days: await _week.timetable.weeksAhead(_key.id) * DateTime.daysPerWeek)),
        ))
          if (rooms[c.roomId] case final room? when meets(c.startsAt, c.endsAt))
            (isClass: true, title: c.serviceName, room: room.name, at: room.at, startsAt: c.startsAt, endsAt: c.endsAt),
        for (final r in demoRoomsReservedOf(_space.money).kept)
          if (r.workspaceId == _key.id && r.details.state != RoomReservationState.cancelled)
            if (rooms[r.roomId] case final room? when meets(r.details.startsAt, r.details.endsAt))
              (isClass: false, title: '', room: '', at: room.at, startsAt: r.details.startsAt, endsAt: r.details.endsAt),
      ],
      if (_booksPlaces) ..._booked(meets),
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  /// The bookings of places whose time [meets] what is asked for.
  Iterable<DemoStanding> _booked(bool Function(DateTime start, DateTime end) meets) sync* {
    final plan = demoPlanPlaces(_space, _key);
    for (final b in _space.reservations.reservations) {
      if (!b.isActive || !meets(b.startsAt, b.endsAt)) continue;
      final (kind, id) = switch (b) {
        _ when b.seatId != null => (PlaceKind.seat, b.seatId!),
        _ when b.deskId != null => (PlaceKind.desk, b.deskId!),
        _ when b.officeId != null => (PlaceKind.office, b.officeId!),
        _ => (PlaceKind.level, b.levelId ?? ''),
      };
      if (plan[(kind: kind.name, id: id)] case final at?) {
        yield (isClass: false, title: '', room: '', at: at, startsAt: b.startsAt, endsAt: b.endsAt);
      }
    }
  }

  /// The classes given every week in a room that stands on a place.
  Future<List<DemoWeeklyClass>> weekly() async {
    final rooms = await _rooms(), week = _week;
    if (rooms.isEmpty) return const [];
    return [
      for (final (:entry, :title) in await week.weekly())
        if (rooms[entry.roomId] case final room?)
          (
            id: entry.id,
            title: title,
            room: room.name,
            at: room.at,
            weekday: entry.weekday,
            startMinute: entry.startMinute,
            until: entry.validUntil,
            dates: (from, until) => week.datesInRoom(entry, from: from, until: until),
          ),
    ];
  }
}
