// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The end edges a running booking may move to under the workspace's
// granularity: which later or earlier end the booking's actions
// (ReservationDetailActions) may offer, and where a clock pick lands.
import 'package:flutter/material.dart';

import '../../../../core/time/calendar_days.dart';
import '../../../../core/time/workspace_time.dart';
import '../../domain/reservation.dart';
// The half-day windows and the granularity, through the seat actions' one door
// to the other features.
import '../seat_tap/seat_tap_features.dart' show BookingGranularity, HalfDayWindows;

/// The workspace day booking [r] starts on: the day whose edges its end
/// moves between.
DateTime bookingDayOf(Reservation r) => WorkspaceTime.dateOf(r.startsAt);

/// The next canonical LATER end for running booking [r] under
/// [granularity] (#574), or null when nothing later exists: under half-day
/// granularity a morning grows to the day's end; grids/hours/flexible may
/// pick any later time; a booking already at its day's end has nowhere to
/// grow.
DateTime? laterEndOf(Reservation r, BookingGranularity granularity) {
  final day = WorkspaceTime.dateOf(r.startsAt);
  final dayEnd = HalfDayWindows.fullDay(day).end;
  if (granularity == BookingGranularity.halfDay ||
      granularity == BookingGranularity.fullDay) {
    return r.endsAt.isBefore(dayEnd) ? dayEnd : null;
  }
  // Grids, hours, flexible: anything later the same day works — the
  // picker decides; the day's midnight bounds it.
  final next = addCalendarDays(day, 1);
  final midnight = WorkspaceTime.at(next.year, next.month, next.day);
  return r.endsAt.isBefore(midnight) ? midnight : null;
}

/// The canonical EARLIER end running booking [r] may shrink to at [now]
/// under [granularity] (#638), or null when nothing earlier is reachable.
/// Day-based granularity has exactly one earlier canonical edge — the
/// half-day boundary — and it only counts while it still lies ahead of
/// [now] (and after the immovable start). Grids/hours/flexible let the
/// picker choose: they qualify as soon as one whole step still fits between
/// now and the current end.
DateTime? earlierEndOf(
  Reservation r,
  DateTime now,
  BookingGranularity granularity,
) {
  final day = WorkspaceTime.dateOf(r.startsAt);
  if (granularity.isDayBased) {
    final boundary = HalfDayWindows.morning(day).end;
    return boundary.isBefore(r.endsAt) &&
            boundary.isAfter(now) &&
            boundary.isAfter(r.startsAt)
        ? boundary
        : null;
  }
  // The picker decides; one grid step ahead of now is the earliest
  // end that can still be reached.
  final step = granularity.stepMinutes ?? 15;
  final earliest = now.add(Duration(minutes: step));
  return earliest.isBefore(r.endsAt) ? earliest : null;
}

/// One snapped instant on [day] from the clock pick [picked] — the SHARED
/// grid rule ([BookingGranularity.snapMinutesOfDay], #638), so extend and
/// shrink can never drift apart the way they had.
DateTime snappedOnDay(
  DateTime day,
  TimeOfDay picked,
  BookingGranularity granularity,
) {
  final minutes = granularity.snapMinutesOfDay(
    picked.hour * 60 + picked.minute,
  );
  return WorkspaceTime.at(
    day.year,
    day.month,
    day.day,
  ).add(Duration(minutes: minutes.clamp(0, 24 * 60)));
}
