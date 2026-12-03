// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1865 — the booking adapter: what the recorder may say about a
// booking, derived from what the member asked for and from what the
// booking command actually threw. Pure: no provider, no widget, no clock.
// What it returned is read by the booking feature itself
// (reservations/application/booking_outcome_observation.dart, #2495): the
// recorder names no booking type.
//
// Only categories leave here. Whom a booking is for becomes "self" or
// "another member", never the member; a refusal becomes "a conflict" or
// "a policy", never the server's words; a reservation id never appears.

import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_task_recording/step_values.dart';
import 'package:meta/meta.dart';

import '../../../core/booking/my_seat_action.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/trace/trace_logger.dart' show isTransientNetworkFailure;
import '../domain/action_registry.dart';
import '../domain/booking_field.dart';

/// One observation to hand to the recorder.
typedef Observation = ({String outcome, Map<String, Object?> payload});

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

/// A day chosen, as a date.
StepValues dayValues(DateTime day) => StepValues.of({
  'date': TextValue(isoDay(day)),
});

/// A period chosen, as its two instants (UTC, exact).
StepValues periodValues(DateTime start, DateTime end) => StepValues.of({
  'start': TextValue(start.toUtc().toIso8601String()),
  'end': TextValue(end.toUtc().toIso8601String()),
});

/// A resource chosen, by its name.
StepValues resourceValues(String name) =>
    name.isEmpty ? StepValues.none : StepValues.of({'resource': TextValue(name)});

/// What a thrown error says. A lost connection or a timeout is an
/// outcome nobody can vouch for: the booking may or may not exist. Any
/// other error is the server refusing, sorted into a category by its
/// code or wording — which is then thrown away.
Observation bookingErrorObservation(Object error) => errorObservation(
  error,
  refused: RecorderOutcomes.bookingRefused,
  unknown: RecorderOutcomes.bookingUnknown,
);

/// The same reading of an error, for any command's own outcome ids.
Observation errorObservation(
  Object error, {
  required String refused,
  required String unknown,
}) {
  if (error is TimeoutException || isTransientNetworkFailure(error)) {
    return (outcome: unknown, payload: const <String, Object?>{});
  }
  return (outcome: refused, payload: {'refusal': refusalCategory(error)});
}

/// #1881 A — my own reservation's sheet: the command a choice is, and
/// the outcome its success records. Null for a choice that is no command
/// (a deletion request is recorded on its own sheet).
({String action, String done})? myReservationCommand(MySeatAction choice) =>
    switch (choice) {
      MySeatAction.checkIn => (
        action: RecorderActions.checkIn,
        done: RecorderOutcomes.checkedIn,
      ),
      MySeatAction.checkOut => (
        action: RecorderActions.checkOut,
        done: RecorderOutcomes.checkedOut,
      ),
      MySeatAction.cancel => (
        action: RecorderActions.cancelReservation,
        done: RecorderOutcomes.cancelled,
      ),
      MySeatAction.requestDeletion => null,
    };

/// The refusal category of a server error.
@visibleForTesting
String refusalCategory(Object error) {
  final text = error.toString().toLowerCase();
  bool any(List<String> marks) => marks.any(text.contains);
  if (any([
    '23p01',
    'overlap',
    'conflict',
    'already booked',
    'already reserved',
    'taken',
  ])) {
    return 'conflict';
  }
  if (any(['quota', 'allowance', 'simultaneous', 'limit'])) return 'quota';
  if (any(['closed', 'opening hours', 'outside the opening'])) {
    return 'closed';
  }
  if (any([
    PgCode.insufficientPrivilege,
    'permission',
    'not allowed',
    'not an admin',
    'forbidden',
  ])) {
    return 'permission';
  }
  if (any(['policy', 'horizon', 'past', 'duration', 'granularity'])) {
    return 'policy';
  }
  return 'other';
}

/// Where [day] sits relative to [today], as a category. Both are dates
/// in the workspace's own calendar; the day itself is never recorded.
String dateRelation(DateTime day, DateTime today) {
  final d = DateTime.utc(day.year, day.month, day.day);
  final t = DateTime.utc(today.year, today.month, today.day);
  final days = d.difference(t).inDays;
  if (days < 0) return 'past';
  if (days == 0) return 'today';
  if (days == 1) return 'tomorrow';
  // Monday is 1, Sunday 7: the rest of this week.
  if (days <= DateTime.sunday - today.weekday) return 'later_this_week';
  return 'later';
}

/// The period a picked window is, as a category: a long window is the
/// full day, otherwise the half it starts in. [startHour] is the
/// workspace's wall-clock hour.
String periodOf({required int startHour, required Duration length}) {
  if (length >= const Duration(hours: 7)) return 'full_day';
  return startHour < 12 ? 'morning' : 'afternoon';
}
