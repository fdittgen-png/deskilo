// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Bookings of places changed on a board: what may be changed, what the business's rules say while a booking is still in the
// hand, and the change itself. The server decides again; a booking keeps its id, so nothing is cancelled and no place is
// lost between two writes.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/trace/trace_logger.dart';
import '../../core/ui/board/board_ask.dart';
import '../../features/events/providers/event_providers.dart' show invalidateBookingData;
import '../../features/plan/domain/seat.dart';
import '../../features/reservations/application/change_reservation.dart';
import '../../features/reservations/application/rental_invoiced_move.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/presentation/booking_error_text.dart';
import '../../features/reservations/presentation/booking_gate_scope.dart';
import '../../features/reservations/presentation/widgets/own_booking_offers.dart';
import '../../features/reservations/presentation/widgets/rental_invoiced_dialog.dart';
import '../../features/reservations/presentation/widgets/reservation_detail_sheet.dart'
    show captureBoundReservation, reservationActionsOf;
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';

/// What the person may do to [booking] by hand: what its own sheet offers them, on a booking of theirs and, for whoever runs
/// the desk, on anybody's. A business that books whole and half days has bookings that go to another day or place, never to
/// another hour, so not on a board that shows them [amongHours].
Set<ItemAct> bookingActs(WidgetRef ref, Reservation booking, {required bool amongHours}) {
  final mine = booking.memberId == ref.watch(myMemberProvider).value?.id,
      manages = ref.watch(actsForReservationsProvider);
  if (!mine && !manages) return const {};
  final actions = reservationActionsOf(ref, booking, bound: null);
  final offers = bookingOffers(ref, booking, actions, mine: mine, manages: manages);
  final byDay = ref.watch(bookingGranularityProvider).value?.isDayBased ?? true;
  return {
    if (offers.editable && !(byDay && amongHours)) ItemAct.move,
    if (!byDay && (offers.editable || offers.extendable || offers.endEarlyable)) ItemAct.resize,
    if (offers.movable) ItemAct.reassign,
  };
}

/// Keeps the business's booking rules read while a board stands, so that they are there when a hand or the booking's form
/// asks for them: a rule nobody listens to is read only then, and until it has answered nothing is known.
void keepBookingRules(WidgetRef ref) => bookingGateOf(ref, watch: true);

/// What the business's booking rules say of [change], in the words its booking form uses. [seat] is the place it would
/// stand on.
Verdict judgeBooking<T>(
  WidgetRef ref,
  AppLocalizations l10n,
  BoardChange<T> change,
  BoardFacts<T> facts, {
  Seat? seat,
}) {
  final after = change.after, before = change.before;
  if (after == null || change.changesNothing) return const Fits();
  // a booking that has begun keeps its start
  if (before != null && before.start.isBefore(facts.now) && !after.startsWith(before)) {
    return const Blocks(BoardIssue.past);
  }
  final gate = bookingGateOf(ref);
  if (!after.end.isAfter(facts.now) && !(gate?.policies.allowPastBookings ?? false)) {
    return const Blocks(BoardIssue.past);
  }
  // a new booking of whole or half days takes its hours from the form
  if (gate == null || before == null && gate.granularity.isDayBased) return const Fits();
  final refusal = gate.refusalFor(start: after.start, end: after.end, walkUp: false, seat: seat);
  return refusal == null
      ? const Fits()
      : Blocks(
          BoardIssue.other,
          bookingRefusalText(l10n, refusal, policies: gate.policies, stepMinutes: gate.granularity.stepMinutes),
        );
}

/// Carries [change] of [booking] out, once the person agreed where the business wants that asked: to another place, called
/// [to], with its times in one step, to another end, or to other times.
Future<ChangeResult<T>> moveBooking<T>(
  BuildContext context,
  WidgetRef ref,
  BoardChange<T> change,
  Reservation booking, {
  required BoardZone zone,
  String? to,
}) async {
  final l10n = context.l10n, before = change.before!, after = change.after!;
  final step = ref.read(bookingGranularityProvider).value?.stepMinutes;
  final mine = booking.memberId == ref.read(myMemberProvider).value?.id;
  // taken before the first wait: a switch of the business meanwhile sends nothing
  final bound = captureBoundReservation(ref);
  if (bound == null || !await confirmBoardMove(context, ref, change, zone: zone, mine: mine, to: to)) {
    return const Declined();
  }
  try {
    await bound.withReservations(
      (bookings) => switch (after) {
        _ when change.changesResource => bookings.movePlace(
          booking.id,
          seatId: after.resourceId!,
          startsAt: after.start,
          endsAt: after.end,
        ),
        _ when after.startsWith(before) => changeReservationEnd(bookings, booking, end: after.end),
        _ => rescheduleReservation(bookings, booking, start: after.start, end: after.end),
      },
    );
  } on Object catch (error, stack) {
    TraceLogger.instance.warn('calendar', 'booking not changed on the board', error: error, stackTrace: stack);
    if (rentalInvoicedMoveOf(error) case final billed? when context.mounted) {
      await showRentalInvoicedDialog(context, billed);
      return const Declined();
    }
    // refused: somebody may have been faster, so what the page shows is read again
    if (context.mounted) invalidateBookingData(ref);
    return Refused(words: bookingErrorText(l10n, error, l10n.reserveBookingFailed, stepMinutes: step));
  }
  if (context.mounted) invalidateBookingData(ref);
  return Applied(undo: change.inverse);
}
