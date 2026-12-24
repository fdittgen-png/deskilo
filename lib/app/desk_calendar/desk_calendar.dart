// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places of a business and their bookings, without a widget: what the
// filter keeps and the places a board has a row for. Dates here are
// business-calendar dates (date-only values); instants come from the
// business's calendar, never the device's.
import '../../core/i18n/week_start.dart';
import '../../features/plan/domain/floor_plan.dart';
import '../../features/plan/domain/seat.dart';
import '../../features/reservations/domain/reservation.dart';

/// The three periods the planner of the classes shows.
enum DeskView { day, week, month }

/// The days that are read: [from] to [to], half-open, date-only.
typedef DeskSpan = ({DateTime from, DateTime to});

DateTime _plusDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

/// The days [view] spans around [anchor], in the reader's week
/// ([firstWeekday]).
DeskSpan deskSpanOf(DeskView view, DateTime anchor, int firstWeekday) =>
    switch (view) {
      DeskView.day => (from: anchor, to: _plusDays(anchor, 1)),
      DeskView.week => () {
        final first = startOfWeek(anchor, firstWeekday);
        return (from: first, to: _plusDays(first, 7));
      }(),
      DeskView.month => (
        from: DateTime(anchor.year, anchor.month),
        to: DateTime(anchor.year, anchor.month + 1),
      ),
    };

/// The anchor [steps] periods away: a day, a week, a month (the same day of
/// month where the month has it, else its last).
DateTime shiftDeskAnchor(DeskView view, DateTime anchor, int steps) =>
    switch (view) {
      DeskView.day => _plusDays(anchor, steps),
      DeskView.week => _plusDays(anchor, 7 * steps),
      DeskView.month => () {
        final first = DateTime(anchor.year, anchor.month + steps);
        final last = DateTime(first.year, first.month + 1, 0).day;
        return DateTime(
          first.year,
          first.month,
          anchor.day > last ? last : anchor.day,
        );
      }(),
    };

/// The weeks a month grid draws: whole weeks (of the reader's week) from the
/// one holding the month's first day to the one holding its last.
List<List<DateTime>> deskMonthWeeks(DateTime anchor, int firstWeekday) {
  final first = DateTime(anchor.year, anchor.month);
  final last = DateTime(anchor.year, anchor.month + 1, 0);
  var week = startOfWeek(first, firstWeekday);
  final weeks = <List<DateTime>>[];
  while (!week.isAfter(last)) {
    weeks.add([for (var i = 0; i < 7; i++) _plusDays(week, i)]);
    week = _plusDays(week, 7);
  }
  return weeks;
}

/// What the places are narrowed by. A null field keeps everything.
class DeskFilter {
  const DeskFilter({this.levelId, this.kind, this.memberId, this.status});

  final String? levelId;
  final ResourceKind? kind;
  final String? memberId;
  final ReservationStatus? status;

  DeskFilter withLevel(String? id) =>
      DeskFilter(levelId: id, kind: kind, memberId: memberId, status: status);
  DeskFilter withKind(ResourceKind? k) =>
      DeskFilter(levelId: levelId, kind: k, memberId: memberId, status: status);
  DeskFilter withMember(String? id) =>
      DeskFilter(levelId: levelId, kind: kind, memberId: id, status: status);
  DeskFilter withStatus(ReservationStatus? s) =>
      DeskFilter(levelId: levelId, kind: kind, memberId: memberId, status: s);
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
/// One list serves the grid and the table, so they cannot disagree.
List<Reservation> deskBookingsIn(
  Iterable<Reservation> all,
  DeskFilter filter, {
  required DateTime from,
  required DateTime to,
  required DeskPlaceFacts facts,
}) {
  final seen = <String>{};
  final out = <Reservation>[];
  for (final r in all) {
    if (!seen.add(r.id)) continue;
    if (!(r.startsAt.isBefore(to) && r.endsAt.isAfter(from))) continue;
    if (filter.status != null ? r.status != filter.status : !r.held) continue;
    if (filter.memberId != null && r.memberId != filter.memberId) continue;
    final target = bookingTargetId(r);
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
/// not among [plans] comes last.
List<DeskPlace> deskPlaceRows({
  required List<FloorPlan> plans,
  required DeskFilter filter,
  required List<Reservation> bookings,
  required Map<String, String> names,
  required Map<String, String> levelOf,
}) {
  final seats = <String?, List<DeskPlace>>{};
  final taken = <String>{};
  for (final plan in plans) {
    if (filter.levelId != null && plan.levelId != filter.levelId) continue;
    final rows = seats.putIfAbsent(plan.levelId, () => []);
    // #4815 -- in the order a person reads them: 2 before 10, never the plan's drawing order
    for (final seat in [...plan.seats]..sort((a, b) => _naturalCompare(a.name, b.name))) {
      if (filter.kind != null && seat.resourceKind != filter.kind) continue;
      taken.add(seat.id);
      rows.add(
        DeskPlace(id: seat.id, name: seat.name, levelId: plan.levelId, seat: seat),
      );
    }
  }
  final others = <DeskPlace>[];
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
