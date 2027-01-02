// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which places a guest pass cannot have: what the plan of the floors and the bookings say, as the page of the plan reads
// them.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/time/business_calendar.dart';
import '../features/money/domain/guest_pass.dart';
import '../features/money/providers/guest_pass_taken_seam.dart';
import '../features/reservations/domain/seat_state_logic.dart';
import '../features/reservations/providers/reservation_providers.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'space_rental/rentable_places.dart' show floorsWithPlans;

/// Gives the sale of a guest pass the seats that are taken: booked, alone or with their table, room or floor, or closed,
/// during any stay of the pass.
final Override guestPassTakenSeatsFromApp = guestPassTakenSeatsProvider.overrideWith((ref, time) async {
  final bookings = ref.watch(reservationRepositoryProvider);
  final calendar = ref.watch(businessCalendarProvider);
  final floorsRead = floorsWithPlans(ref);
  final workspaceId = await currentWorkspaceId(ref);
  final floors = await floorsRead;
  if (workspaceId == null) return const {};
  final stays = guestPassStays(time, (year, month, day, hour, minute) => businessAt(calendar, year, month, day, hour, minute));
  // one read for the whole pass, from its first hour to its last
  final read = await bookings.fetchWindow(workspaceId, from: stays.first.from, to: stays.last.to);
  // a stay that was ended keeps its colour on the plan, but its place can be booked again
  final active = [
    for (final r in read)
      if (r.isActive) r,
  ];
  return {
    for (final (level: _, :plan) in floors)
      for (final seat in plan.seats)
        if (stays.any(
          (stay) =>
              seatStateInRange(
                plan: plan,
                seat: seat,
                reservations: active,
                myMemberId: null,
                from: stay.from,
                to: stay.to,
              ) !=
              SeatState.free,
        ))
          seat.id,
  };
});
