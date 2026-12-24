// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a booking says of itself while it is reported: derived from what the
// member asked for and from what the booking command actually threw. Pure: no
// provider, no widget, no clock. What it returned is read in
// booking_outcome_observation.dart.
//
// Only categories leave here. Whom a booking is for becomes "self" or
// "another member", never the member; a refusal becomes "a conflict" or
// "a policy", never the server's words; a reservation id never appears.

import 'package:deskilo_task_recording/step_values.dart';

import '../../../core/booking/my_seat_action.dart';
import '../../../core/booking/reservation_outcomes.dart';
import '../../../core/observe/command_outcome.dart';
import '../domain/booking_field.dart';
import '../domain/booking_tasks.dart';

/// The attempt's payload: what was asked for, as categories.
Map<String, Object?> bookingAttemptPayload({
  required bool forSomeoneElse,
  required bool series,
  required bool checkIn,
}) => {
  BookingField.forWhom.wire: forSomeoneElse ? 'other_member' : 'self',
  BookingField.repeat.wire: series ? 'series' : 'once',
  BookingField.checkIn.wire: checkIn ? 'yes' : 'no',
};

/// What was asked for, as the values a recording that captures values keeps:
/// the window (UTC, exact), the resource by its name, the end of a series.
/// Never whom it is for — that stays a category in the payload.
StepValues bookingAttemptValues({
  required DateTime start,
  required DateTime end,
  String? resource,
  DateTime? until,
}) => StepValues.of({
  'start': TextValue(start.toUtc().toIso8601String()),
  'end': TextValue(end.toUtc().toIso8601String()),
  if (resource != null && resource.isNotEmpty) 'resource': TextValue(resource),
  if (until != null) 'repeat_until': TextValue(until.toUtc().toIso8601String()),
});

/// What a thrown error says. A lost connection or a timeout is an
/// outcome nobody can vouch for: the booking may or may not exist. Any
/// other error is the server refusing, sorted into a category by its
/// code or wording — which is then thrown away.
Observation bookingErrorObservation(Object error) => errorObservation(
  error,
  refused: BookingOutcomes.refused,
  unknown: BookingOutcomes.unknown,
);

/// #1881 A — my own reservation's sheet: the command a choice is, and
/// the outcome its success records. Null for a choice that is no command
/// (a deletion request is recorded on its own sheet).
({String action, String done})? myReservationCommand(MySeatAction choice) =>
    switch (choice) {
      MySeatAction.checkIn => (
        action: BookingActions.checkIn,
        done: ReservationOutcomes.checkedIn,
      ),
      MySeatAction.checkOut => (
        action: BookingActions.checkOut,
        done: ReservationOutcomes.checkedOut,
      ),
      MySeatAction.cancel => (
        action: BookingActions.cancelReservation,
        done: ReservationOutcomes.cancelled,
      ),
      MySeatAction.requestDeletion => null,
    };
