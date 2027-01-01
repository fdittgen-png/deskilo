// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1234 — what the member chose in the booking sheet, sent and answered: a
// maintenance block, or a booking (a series names the dates that would fail
// first, #2575), with the task recorder's attempt before the command and its
// real answer after (#1865), and a sentence for every outcome (#663): booked,
// sent for confirmation, a series, refused, not saved, or the answer lost
// (#1855). WHICH write a booking is lives in `application/book_seat.dart`.
import 'package:flutter/foundation.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../application/book_seat.dart';
import '../../application/booking_outcome_observation.dart';
import '../../application/booking_recovery.dart';
import '../../domain/series_preview.dart';
import '../../providers/booking_made_provider.dart';
import '../../providers/reservation_providers.dart';
import '../booked_for_text.dart';
import '../booking_error_text.dart';
import '../booking_feedback.dart';
import '../booking_trace_points.dart';
import '../widgets/booking_recovery_sheet.dart';
import '../widgets/booking_sheet.dart';
import '../widgets/reference_open.dart';
import '../widgets/reservation_detail_sheet.dart' show BoundReservation;
import '../widgets/series_preview_dialog.dart';
import '../widgets/series_result_dialog.dart';
import 'blocked_seat_tap.dart';
import 'seat_action_scope.dart';
import 'seat_tap_features.dart';

/// Where a choice is booked: the workspace, who books, whether the sheet
/// opened on the live window, and the context it is bound to (#4157).
typedef SeatBookingAsk = ({
  String workspaceId,
  String? myMemberId,
  bool liveWindow,
  BoundReservation bound,
});

/// Sends [choice] for [seat] and says what the server did with it.
Future<void> submitSeatBooking(
  SeatActionScope scope,
  BookingChoice choice,
  Seat seat,
  SeatBookingAsk ask,
) async {
  final SeatActionScope(:context, :ref) = scope;
  final (:workspaceId, :myMemberId, :liveWindow, :bound) = ask;
  final l10n = context.l10n;
  // Blocking is not a booking: it takes the seat OUT of service from now,
  // open-ended, and returns before any reservation is created.
  if (choice.block) {
    await setSeatBlock(
      scope,
      seat.id,
      from: ref.read(clockProvider).now().toUtc(),
    );
    return;
  }

  // #2575 — a series names the dates that would fail before it books.
  final seriesAsk = ownSeriesAsk(choice, workspaceId, seat.id, myMemberId);
  SeriesPreviewer previewer() => ref.read(seriesPreviewerProvider);
  if (!await confirmSeriesPreview(context, previewer, seriesAsk) ||
      !context.mounted) {
    return;
  }
  if (!await scope.stillBound(bound)) return; // #4157: the preview was an await

  // #1865 — the task recorder notes the attempt BEFORE the command and what
  // the command actually answered; it never changes either.
  final recorded = taskObserver.attempt(BookingActions.confirmBooking,
    payload: bookingAttemptPayload(
      forSomeoneElse:
          choice.forMemberId != null && choice.forMemberId != myMemberId,
      series: choice.pattern != null,
      checkIn: choice.walkUp || choice.checkInNow,
    ),
    values: bookingAttemptValues(
      start: choice.start,
      end: choice.end,
      resource: seat.name,
      until: choice.until,
    ),
  );
  try {
    traceIfReservedWithoutCheckIn(
      choice,
      seat,
      myMemberId,
      liveWindow: liveWindow,
    );
    final outcome = await bound.book(
      (
        workspaceId: workspaceId,
        seatId: seat.id,
        start: choice.start,
        end: choice.end,
        // #687, #2016 — what the member CONFIRMED in the sheet: a walk-up
        // checks in atomically ("I am sitting here"); a reservation checks in
        // only with its own explicit switch.
        checkIn: choice.walkUp || choice.checkInNow,
        forMemberId: choice.forMemberId,
        pattern: choice.pattern,
        until: choice.until,
      ),
      // #1855 — the plain booking keeps its intent until the answer is in.
      myMemberId: myMemberId,
    );
    recorded?.resolveWith(bookingOutcomeObservation(outcome));
    // #4157 — its answer stays with its origin, not the new context.
    if (!await bound.isCurrent() || !context.mounted) return;
    ref.read(bookingsMadeProvider.notifier).tell(switch (outcome) {
      Booked(:final reservationId) || SentForConfirmation(:final reservationId) => reservationId,
      SeriesBooked() => null,
    });
    await _announce(scope, outcome, seat);
  } on BookingIntentNotSaved catch (e, st) {
    // Nothing was sent: an unprotected mutation is worse than none.
    recorded?.resolveWith(bookingErrorObservation(e));
    traceBookingFailed(
      error: e,
      stackTrace: st,
      seat: seat,
      start: choice.start,
      end: choice.end,
      checkIn: choice.checkInNow,
      series: false,
      member: myMemberId,
    );
    if (!context.mounted) return;
    AppSnack.error(context, bookingRecoveryNotSavedText(l10n), replace: true);
    return;
  } on BookingOutcomeUnknown catch (e, st) {
    // #1855 — sent, answer lost: neither a success nor a failure. The intent
    // is kept; the member checks or resumes it, never re-books.
    TraceLogger.instance.warn(
      'reservations',
      'booking answer lost; intent kept',
      error: e,
      stackTrace: st,
    );
    recorded?.resolveWith(bookingErrorObservation(e.cause));
    // #4157 — the intent is kept for ITS context; resumed only there.
    if (!await bound.isCurrent() || !context.mounted) return;
    await showBookingRecoverySheet(
      context,
      ref,
      e.intent,
      spaceName: seat.name,
    );
    if (context.mounted) invalidateBookingData(ref);
    return;
  } on Object catch (e, st) {
    recorded?.resolveWith(bookingErrorObservation(e));
    debugPrint('reserve hub booking failed: $e\n$st');
    // #1030 — the seat, the window and the SERVER'S OWN answer, so a refusal
    // the app renders generically is still diagnosable.
    traceBookingFailed(
      error: e,
      stackTrace: st,
      seat: seat,
      start: choice.start,
      end: choice.end,
      checkIn: choice.walkUp || choice.checkInNow,
      series: choice.pattern != null,
      member: ref.read(myMemberProvider).value?.id,
    );
    if (!context.mounted) return;
    // #687 — say what was ATTEMPTED: a live tap is a walk-up check-in.
    AppSnack.error(
      context,
      scope.errorText(
        l10n,
        e,
        choice.walkUp ? l10n.planCheckInFailed : l10n.reserveBookingFailed,
      ),
      replace: true,
      wayOut: bookingWayOut(l10n, e),
    );
    // refused: somebody may have been faster, so what the page shows is read again
    invalidateBookingData(ref);
    return;
  }
  if (!context.mounted) return;
  invalidateBookingData(ref);
}

/// #663 — says what the SERVER did with a booking of [seat], never what the
/// app asked for.
Future<void> _announce(
  SeatActionScope scope,
  BookingOutcome outcome,
  Seat seat,
) async {
  final SeatActionScope(:context, :ref) = scope;
  final l10n = context.l10n;
  switch (outcome) {
    case SentForConfirmation(:final subjectMemberId):
      AppSnack.success(context, bookedForText(l10n, ref, subjectMemberId), replace: true);
    case Booked(
      :final reservationId,
      :final checkedIn,
      :final start,
      :final end,
    ):
      announceBooking(
        context,
        l10n,
        checkedIn: checkedIn,
        start: start,
        end: end,
        spaceName: seat.name,
        now: ref.read(clockProvider).now(),
        onOpen: () => openReservationById(context, ref, reservationId),
      );
    case SeriesBooked(:final result):
      await showSeriesResultDialog(context, result);
  }
}
