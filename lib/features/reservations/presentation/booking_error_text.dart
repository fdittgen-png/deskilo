// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/codes/dk_code.dart';
import '../../../core/trace/refusal_action.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/server_answer_text.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/booking_policies.dart';
import '../domain/booking_gate.dart';
import '../domain/reservation_refusal.dart';

export '../domain/reservation_refusal.dart'
    show ReservationRefusalKind, ReservationRefused, isBlockedByOtherError;

/// THE booking-failure → user-message mapper (maintainability audit: this
/// switch was pasted, and drifting, across four screens). Maps the server's
/// refusal (read once at the data boundary, #4156: a [ReservationRefused]) to
/// its localized explanation (#3810); anything the app does not know, or that
/// is not a refusal, falls back to [fallback]. The words live here, not in the
/// domain, and never come from the server's text.
String bookingErrorText(
  AppLocalizations l10n,
  Object error,
  String fallback, {
  int? stepMinutes,
}) {
  // a server that was too slow or went away: a booking the server answered is a refusal by its type, so its cause is read
  final answer = serverAnswerText(l10n, error is ReservationRefused ? error.cause ?? error : error);
  if (answer != null) return answer;
  // #1241 — a dropped connection is not "something went wrong": the request never reached the server, and the booking was
  // not made, or only the answer went missing, and it may stand (#5908).
  final lost = connectionLostText(l10n, error);
  if (lost != null) return lost;
  if (error is! ReservationRefused) return fallback;
  final words = _refusalWords(l10n, error.refusal, stepMinutes);
  if (words != null) return words;
  // a function that was switched off while the sheet was open is named, as on every other page
  final cause = error.cause;
  return (cause == null ? null : functionOffText(l10n, cause)) ?? fallback;
}

/// The way out offered beside [bookingErrorText]: to the functions of the business where one that is off refused the
/// booking and the person may change them, else null.
RefusalAction? bookingWayOut(AppLocalizations l10n, Object error) => switch (error) {
  ReservationRefused(:final cause?) => refusalLinkOf(l10n, cause),
  _ => null,
};

/// The words of a server refusal, or null for one the app does not read.
/// [stepMinutes] is the grid the screen knows, when the server named none.
String? _refusalWords(
  AppLocalizations l10n,
  ReservationRefusal refusal,
  int? stepMinutes,
) => switch (refusal.kind) {
  // #4841 — the simultaneous-bookings refusal names the limit in force.
  ReservationRefusalKind.coded when refusal.code == DkCode.dkk19 =>
    l10n.bookingSimultaneousLimit(
      refusal.limit ?? BookingPolicies.defaultSimultaneous,
    ),
  // #5158 — a place it belongs to is taken (the seat's desk, office or level
  // reserved as a whole): the hierarchy guard's words (#1908), whichever path
  // refused it first.
  ReservationRefusalKind.coded
      when refusal.code == DkCode.dkk26 && refusal.parentTaken =>
    l10n.bookingSpaceChainTaken,
  // cancelling a rental, or making it a repeat, is refused for another reason than moving it: nothing here is about its place
  ReservationRefusalKind.coded
      when refusal.code == DkCode.dkk46 && refusal.businessChanges =>
    l10n.bookingRentedByBusiness,
  ReservationRefusalKind.coded => _words[refusal.code]?.call(
    l10n,
    refusal.minutes,
    refusal.days,
    stepMinutes,
  ),
  ReservationRefusalKind.spaceChainTaken => l10n.bookingSpaceChainTaken,
  ReservationRefusalKind.alreadyReserved => l10n.levelConflict,
  ReservationRefusalKind.notAllowed => l10n.bookingNotAllowedError,
  ReservationRefusalKind.badgeRejected ||
  ReservationRefusalKind.notCheckedIn ||
  ReservationRefusalKind.unknown => null,
};

typedef _Words = String Function(
  AppLocalizations l10n,
  int? minutes,
  int? days,
  int? step,
);

/// Every code 0739 issues, with its words (DKK14 and DKK24 are not issued).
final Map<String, _Words> _words = {
  DkCode.dkk01: (l, _, _, _) => l.planClosedDayError,
  DkCode.dkk02: (l, _, _, _) => l.quotaExceededError,
  DkCode.dkk03: (l, _, _, _) => l.reservationLimitError,
  DkCode.dkk04: (l, _, _, _) => l.planHalfDayError,
  DkCode.dkk05: (l, _, _, _) => l.planFullDayError,
  DkCode.dkk06: (l, m, _, step) => l.planSlotError(m ?? step ?? 15),
  DkCode.dkk07: (l, _, _, _) => l.planSeatBlocked,
  DkCode.dkk08: (l, _, d, _) => l.bookingHorizonError(d ?? 0),
  DkCode.dkk09: (l, m, _, _) => l.bookingTooShortError(m ?? 0),
  DkCode.dkk10: (l, m, _, _) => l.bookingTooLongError(m ?? 0),
  DkCode.dkk11: (l, _, _, _) => l.bookingPastError,
  DkCode.dkk12: (l, _, _, _) => l.bookingWalkUpTodayError,
  DkCode.dkk13: (l, _, _, _) => l.bookingSameDayError,
  DkCode.dkk15: (l, _, _, _) => l.bookingOutsideWalkUpError,
  DkCode.dkk16: (l, _, _, _) => l.bookingOutsideOffError,
  DkCode.dkk17: (l, _, _, _) => l.planCheckInNotYetError,
  DkCode.dkk18: (l, _, _, _) => l.planCheckInOverError,
  // DKK19 names a limit: read above, with it.
  DkCode.dkk20: (l, _, _, _) => l.bookingCheckedInElsewhere,
  DkCode.dkk21: (l, _, _, _) => l.levelNotAllowed,
  DkCode.dkk22: (l, _, _, _) => l.spaceNotWholeBookable,
  DkCode.dkk23: (l, _, _, _) => l.levelFeatureOff,
  DkCode.dkk25: (l, _, _, _) => l.bookingNoLongerCheckedIn,
  DkCode.dkk26: (l, _, _, _) => l.levelConflict,
  DkCode.dkk27: (l, _, _, _) => l.bookingMembershipPaused,
  DkCode.dkk28: (l, _, _, _) => l.bookingNotAMember,
  DkCode.dkk29: (l, _, _, _) => l.bookingNotYours,
  DkCode.dkk30: (l, _, _, _) => l.bookingNotCancellable,
  DkCode.dkk31: (l, _, _, _) => l.bookingRunningKeepsStart,
  DkCode.dkk32: (l, _, _, _) => l.bookingEndMustLieAhead,
  DkCode.dkk33: (l, _, _, _) => l.bookingOnlyUpcoming,
  DkCode.dkk34: (l, _, d, _) => l.bookingSeriesTooLong(d ?? 0),
  DkCode.dkk35: (l, _, _, _) => l.bookingAdminNoLevel,
  DkCode.dkk36: (l, _, _, _) => l.bookingNoLongerReserved,
  DkCode.dkk37: (l, _, _, _) => l.bookingPlaceHoldsClass, // #4690
  DkCode.dkk38: (l, _, _, _) => l.spaceRentalNoFee, // #4690 renting out a space
  DkCode.dkk39: (l, _, _, _) => l.spaceRentalCustomerGone, // #4690
  DkCode.dkk40: (l, _, _, _) => l.spaceRentalOff, // #4690
  DkCode.dkk41: (l, _, _, _) => l.spaceRentalBadPlace, // #4690
  DkCode.dkk43: (l, _, _, _) => l.bookingStartedKeepsPlace,
  DkCode.dkk44: (l, _, _, _) => l.bookingAwaitingDecisionKeepsPlace,
  DkCode.dkk45: (l, _, _, _) => l.bookingSpaceNeedsApprovalNotMoved,
  DkCode.dkk46: (l, _, _, _) => l.bookingRentedKeepsPlace,
  DkCode.dkk48: (l, _, _, _) => l.bookingRentedFloorClosed,
};

/// #814 — the SAME sentences, for a refusal the client foresaw. A
/// surface that asks the gate before acting prints exactly what the
/// server would have answered, so nobody learns two vocabularies.
String bookingRefusalText(
  AppLocalizations l10n,
  BookingRefusal refusal, {
  required BookingPolicies policies,
  int? stepMinutes,
}) => switch (refusal) {
  BookingRefusal.closedDay => l10n.planClosedDayError,
  BookingRefusal.seatBlocked => l10n.planSeatBlocked,
  BookingRefusal.beyondHorizon => l10n.bookingHorizonError(
    policies.advanceHorizonDays,
  ),
  BookingRefusal.tooShort => l10n.bookingTooShortError(
    policies.minDurationMinutes,
  ),
  BookingRefusal.tooLong => l10n.bookingTooLongError(
    policies.maxDurationMinutes,
  ),
  BookingRefusal.past => l10n.bookingPastError,
  BookingRefusal.walkUpNotToday => l10n.bookingWalkUpTodayError,
  BookingRefusal.crossesMidnight => l10n.bookingSameDayError,
  BookingRefusal.outsideHoursOff => l10n.bookingOutsideOffError,
  BookingRefusal.outsideHoursAheadOnly => l10n.bookingOutsideWalkUpError,
};
