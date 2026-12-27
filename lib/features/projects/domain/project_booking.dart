// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The booking of a place an event of a project was made of, as far as the reader may know it.

/// How far the booking of a place is.
enum ProjectBookingState {
  reserved('reserved'),
  checkedIn('checked_in'),
  completed('completed'),
  cancelled('cancelled'),
  released('released'),

  /// A state a newer server names and this app does not know: it says no more than that there is a booking.
  unknown('');

  const ProjectBookingState(this.wire);

  /// The server's name of it.
  final String wire;

  /// The state the server calls [wire].
  static ProjectBookingState of(String? wire) => values.firstWhere((s) => s.wire == wire, orElse: () => unknown);
}

/// The booking an event was made of.
class ProjectBooking {
  const ProjectBooking({required this.state, this.moved = false, this.id});

  final ProjectBookingState state;

  /// Whether the booking has other times by now than the event kept.
  final bool moved;

  /// Which booking it is; null for a reader who may not see it.
  final String? id;

  /// Whether the place is given back.
  bool get gone => state == ProjectBookingState.cancelled || state == ProjectBookingState.released;
}
