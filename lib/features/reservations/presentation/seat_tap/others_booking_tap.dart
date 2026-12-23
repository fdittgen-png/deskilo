// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Someone else's booking on a seat: its sheet for the desk, a message to the
// holder, or who has it until when. The plan's tap on a reserved or
// occupied seat opens it, and so does that booking's row in the seat-day
// sheet (#1813) — one answer, whichever way the booking was reached.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/booking_windows.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/reservation.dart';
import '../../domain/seat_state_logic.dart';
import '../booking_gate_scope.dart';
import '../booking_trace_points.dart';
import '../widgets/message_reserver.dart';
import '../widgets/reservation_detail_sheet.dart';
import 'free_stretch_offer.dart';
import 'seat_action_scope.dart';
import 'seat_tap_features.dart';

/// [state] says whether the seat reads occupied or reserved; the hub's live
/// mode and the staff's powers decide whether a check-in for them is offered.
/// #5231 — [reserveFree] is the free part of the browsed window, offered
/// beside the holder's line.
Future<void> openOthersBooking(
  SeatActionScope scope,
  Seat seat,
  Reservation other,
  SeatState state, {
  FreeStretchOffer? reserveFree,
}) async {
  final SeatActionScope(:context, :ref, :granularity, :isLive) = scope;
  final canCheckInForOthers = scope.actsForOthers;
  final l10n = context.l10n;
  final names = ref.read(memberNamesProvider).value ?? const {};
  final name = names[other.memberId] ?? '';
  // Whoever runs the desk gets the booking's own sheet, as in the calendar, with what only the plan adds: checking the
  // person in while they stand there (live only, window open). The server judges each act again.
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
  final runsDesk = ref.read(actsForReservationsProvider);
  // #814 — admins may END a running check-in where the owner's
  // `admin_check_out` policy allows it (gate on).
  final offerCheckOut =
      runsDesk &&
      other.status == ReservationStatus.checkedIn &&
      (bookingGateOf(ref)?.policies.adminCheckOut ?? false);
  if (offerCheckIn || runsDesk) {
    final deskActs = [
      // the part of the browsed window that is still free, beside the booking that takes the rest
      if (reserveFree case final free?)
        (
          key: const ValueKey('reserve-free-stretch'),
          icon: Icons.event_available_outlined,
          label: l10n.planReserveFreeStretch(
            ref.read(appFormatProvider).time(free.window.start),
            ref.read(appFormatProvider).time(free.window.end),
          ),
          run: () => unawaited(free.reserve()),
        ),
      ...adminSeatActs(
        context,
        ref,
        of: (seat: seat, other: other, name: name),
        offers: (checkIn: offerCheckIn, checkOut: offerCheckOut, message: canMessageReserver(ref, other)),
        stepMinutes: granularity.stepMinutes,
        afterWrite: () => invalidateBookingData(ref),
      ),
    ];
    await showReservationDetail(context, ref, other, deskActs: deskActs);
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
  // #5231 — and reserve the part of the window that is still free.
  final offerMessage = canMessageReserver(ref, other);
  if (offerMessage || reserveFree != null) {
    final format = ref.read(appFormatProvider);
    final reserve = await showBlockedSpaceSheet(
      context,
      ref,
      (
        title: seat.name,
        infoLine: infoLine,
        blocking: other,
        name: name,
        spaceName: seat.name,
      ),
      offerMessage: offerMessage,
      freeLabel: reserveFree == null
          ? null
          : l10n.planReserveFreeStretch(
              format.time(reserveFree.window.start),
              format.time(reserveFree.window.end),
            ),
    );
    if (reserve && context.mounted) await reserveFree?.reserve();
    return;
  }
  AppSnack.info(context, infoLine, replace: true);
}
