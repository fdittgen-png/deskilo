// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a returned booking says of itself, read beside the outcome type. Only
// categories leave: never the member, a reservation id or a date.
import '../../../core/observe/command_outcome.dart' show Observation;
import '../domain/booking_tasks.dart';
import 'book_seat.dart';

/// What a returned [BookingOutcome] says.
Observation bookingOutcomeObservation(
  BookingOutcome outcome,
) => switch (outcome) {
  Booked(:final checkedIn) => (
    outcome: BookingOutcomes.confirmed,
    payload: {'check_in': checkedIn ? 'yes' : 'no'},
  ),
  SentForConfirmation() => (
    outcome: BookingOutcomes.requested,
    payload: const <String, Object?>{},
  ),
  SeriesBooked(:final result) => (
    outcome: BookingOutcomes.seriesBooked,
    payload: {
      'series_result': result.skipped.isEmpty
          ? 'all_booked'
          : 'partially_booked',
    },
  ),
};
