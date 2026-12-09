// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Someone else's booking on a seat: admin actions, a message to the
// holder, or who has it until when. The plan's tap on a reserved or
// occupied seat opens it, and so does that booking's row in the seat-day
// sheet (#1813) — one answer, whichever way the booking was reached.
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/booking_windows.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../events/providers/event_providers.dart';
import '../../../plan/domain/seat.dart';
import '../../../plan/presentation/widgets/admin_seat_actions.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/reservation.dart';
import '../../domain/seat_state_logic.dart';
import '../booking_gate_scope.dart';
import '../booking_trace_points.dart';
import '../widgets/message_reserver.dart';
import 'seat_action_scope.dart';

/// [state] says whether the seat reads occupied or reserved; the hub's live
/// mode and the staff's powers decide whether a check-in for them is offered.
Future<void> openOthersBooking(
  SeatActionScope scope,
  Seat seat,
  Reservation other,
  SeatState state,
) async {
  final SeatActionScope(:context, :ref, :granularity, :isLive) = scope;
  final canCheckInForOthers = scope.actsForOthers;
  final l10n = context.l10n;
  final names = ref.read(memberNamesProvider).value ?? const {};
  final name = names[other.memberId] ?? '';
  // #687 — admin powers on another member's seat came with the
  // Plan tab's job: check them in while they are standing there
  // (#408 — live only, window open, bookForOthers gate) and
  // overrule, which removes the reservation with a notification
  // (#412 — any admin, any time). The server re-checks both.
  final windowOpen = other.checkInWindowOpen(
    ref.read(clockProvider).now(),
    granularity: granularity,
    leeway: ref.read(bookingWindowsProvider).checkInLeeway,
  );
  final offerCheckIn = isLive && canCheckInForOthers && windowOpen;
  if (!offerCheckIn) {
    traceCheckInNotOffered(
      seat: seat,
      other: other,
      live: isLive,
      mayCheckInOthers: canCheckInForOthers,
      windowOpen: windowOpen,
    );
  }
  // #2137 — or a member holding manageReservations through a role.
  final canOverrule = ref.read(actsForReservationsProvider);
  // #814 — admins may END a running check-in where the owner's
  // `admin_check_out` policy allows it (gate on).
  final offerCheckOut =
      canOverrule &&
      other.status == ReservationStatus.checkedIn &&
      (bookingGateOf(ref)?.policies.adminCheckOut ?? false);
  if (offerCheckIn || canOverrule) {
    await runAdminSeatActions(
      context,
      ref,
      seat: seat,
      other: other,
      name: name,
      offerCheckIn: offerCheckIn,
      offerCheckOut: offerCheckOut,
      stepMinutes: granularity.stepMinutes,
      // #622 — admins get the message affordance ON TOP of their
      // admin actions.
      offerMessage: canMessageReserver(ref, other),
      afterWrite: () => invalidateBookingData(ref),
    );
    return;
  }
  final template = state == SeatState.occupied
      ? (l10n.planOccupiedBy(name))
      : (l10n.planReservedBy(name));
  // #908 — display, not wall: a member who asked to read hours in
  // their own timezone must get them here too.
  final until = ref.read(appFormatProvider).time(other.endsAt);
  final infoLine = '$template · ${l10n.planUntil(until)}';
  // #622 — a REGULAR member can message the holder instead of
  // reading a dead-end snack; the flag off keeps the plain line.
  if (canMessageReserver(ref, other)) {
    await showBlockedSpaceSheet(
      context,
      ref,
      title: seat.name,
      infoLine: infoLine,
      blocking: other,
      name: name,
      spaceName: seat.name,
    );
    return;
  }
  AppSnack.info(context, infoLine, replace: true);
}
