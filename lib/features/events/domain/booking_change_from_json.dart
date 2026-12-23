// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the event of a changed booking carries of its places and times, decoded once for the feed's words.

/// Where and when a booking stood: its place by id, and its times.
typedef BookedPlaceAndTimes = ({String placeId, DateTime startsAt, DateTime endsAt});

/// The place and the times in [payload] as they are now, and in its `moved_from` as they were before; null for the one
/// it does not name.
({BookedPlaceAndTimes? before, BookedPlaceAndTimes? now}) bookingChangeOf(Map<Object?, Object?> payload) => (
  before: switch (payload['moved_from']) {
    final Map<Object?, Object?> from => _placeAndTimes(from),
    _ => null,
  },
  now: _placeAndTimes(payload),
);

/// The place and the times [booking] names; null without times.
BookedPlaceAndTimes? _placeAndTimes(Map<Object?, Object?> booking) {
  final starts = DateTime.tryParse('${booking['starts_at']}');
  final ends = DateTime.tryParse('${booking['ends_at']}');
  if (starts == null || ends == null) return null;
  final place = booking['seat_id'] ?? booking['desk_id'] ?? booking['office_id'] ?? booking['level_id'];
  return (placeId: '$place', startsAt: starts, endsAt: ends);
}
