// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the booking sheet is given and what it returns. #4746 -- apart from the sheet.
import '../../../domain/reservation_repository.dart';

/// What the booking sheet returns: the chosen window (start + end), an optional recurrence and who the booking is for (null/self = caller).
class BookingChoice {
  const BookingChoice(
    this.start,
    this.end,
    this.pattern,
    this.until,
    this.forMemberId, {
    this.block = false,
    this.checkInNow = false,
    this.walkUp = false,
  });

  final DateTime start;
  final DateTime end;
  final SeriesPattern? pattern;
  final DateTime? until;
  final String? forMemberId;

  /// True: block the seat for maintenance instead of booking it (#161). Every other field is ignored then.
  final bool block;

  /// #772 — reserve AND check in in one gesture (browsed window contains now); false for a plain reservation.
  final bool checkInNow;

  /// #2016 — the action CONFIRMED in the sheet was a walk-up check-in
  /// ("I am sitting here now"). The caller writes what the member chose
  /// here, never a flag it captured before the sheet opened.
  final bool walkUp;
}

/// #2016 — the walk-up a reservation sheet may switch to: "check in now"
/// as an explicit choice, with its own window and next-booking cap.
typedef WalkUpOption = ({
  DateTime start,
  DateTime end,
  DateTime? cap,
  bool capped,
});
