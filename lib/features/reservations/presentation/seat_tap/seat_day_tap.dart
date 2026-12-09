// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #903 — a seat several people share cannot answer "who has it, and when" with
// one sheet: the tap opens the seat's day instead. A free stretch picked there
// goes on to the booking sheet; a booking row opens the same sheet that booking
// opens on its own seat (#1813).
import '../../../../core/time/clock.dart';
import '../../../../core/time/work_hours.dart';
import '../../../plan/domain/floor_plan.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/seat_state_logic.dart';
import '../../domain/seat_tap_rules.dart';
import '../booking_gate_scope.dart';
import '../widgets/seat_day_sheet.dart';
import 'my_seat_tap.dart';
import 'others_booking_tap.dart';
import 'seat_action_scope.dart';

/// The day on the tapped seat of [plan], when more than one booking shares it;
/// true when the tap was handled here, false when the ordinary tap goes on.
Future<bool> seatDayHandled(
  SeatActionScope scope,
  FloorPlan plan,
  SeatTapAt at, {
  required String? myMemberId,
  required SeatSheetOpener openSheet,
}) async {
  final SeatActionScope(:context, :ref) = scope;
  if (!ref
      .read(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.seatDayTimeline)) {
    return false;
  }
  // #908 — the same workspace-anchored day the plan draws.
  final day = workDayWindow(at.window.start, hours: bookingGateOf(ref)?.hours);
  final segments = seatDaySegments(
    plan: plan,
    seat: at.seat,
    reservations: at.reservations,
    myMemberId: myMemberId,
    dayStart: day.start,
    dayEnd: day.end,
  );
  // One booking behaves exactly as it always did.
  if (segments.length < 2) return false;
  final pick = await showSeatDaySheet(
    context,
    seat: at.seat,
    segments: segments,
    names: ref.read(memberNamesProvider).value ?? const {},
    dayStart: day.start,
    dayEnd: day.end,
    now: ref.read(clockProvider).now(),
  );
  if (pick == null || !context.mounted) return true;
  switch (pick) {
    case SeatDayGap(:final start, :final end):
      await openSheet((
        plan: plan,
        seat: at.seat,
        reservations: at.reservations,
        window: (start: start, end: end),
      ));
    // #1813 — the booking that was TAPPED, by id: resolving it from the seat
    // again would hand every row the first booking of the day.
    case SeatDayBooking(:final segment):
      final booking = at.reservations
          .where((r) => r.id == segment.reservationId)
          .firstOrNull;
      if (booking == null) return true;
      if (segment.isMine) {
        await openMySeat(scope, at.seat, booking);
      } else {
        await openOthersBooking(scope, at.seat, booking, segment.state);
      }
  }
  return true;
}
