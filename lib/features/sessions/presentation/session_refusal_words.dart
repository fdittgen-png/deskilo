// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the words of the session model's refusals (1065): DKO01 a rule of a room, a practitioner or a session,
// the detail naming which; DKO02 a practitioner or a room already occupied for that time. #3633 (1073): DKO03 nothing a
// person holds pays for a session; DKO04 a freeze of what they hold refused, the detail's reason naming why, and the
// desk's give-back of a session refused (1250). DKO08 also the desk's reassignment of an appointment refused. (1075):
// DKO07 a sale or a grant of a session product refused. (1079): DKO11 a subscription changed since it was read.
// #3631 (1074) -- the timetable's: DKO05 the entry changed since it was read, DKO06 moving or cancelling booked
// sessions waits for their messages. #3636 (1095) -- DKO01 already_copied: a session copied twice into one date.
// #4690 -- DKO15: the room's place is booked then. #3636 (1167) -- DKO06 booked_move_removed; DKO01
// booked_unknown. #4804 (1179) -- DKO01 room_too_small: more places than the room holds. #4352 -- DKO01 a practitioner's
// engagement: a member or a supplier of another business, two of one kind at once, one without its link, one ending
// before it starts.
import '../../../core/codes/dk_code.dart';
import '../../../core/failure/problem_report.dart';
import '../../../core/settings/setting_defaults.g.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../l10n/app_localizations.dart';
import '../application/session_refusal_reads.dart' show saleInvoicesOffReason;
import '../domain/session_booking_refusal.dart';
import '../domain/session_desk_tasks.dart' show deskTaskReasonMax;
import '../domain/session_join_requests.dart' show declineReasonMax;
import '../domain/session_refusal.dart';
import '../domain/session_roster_refusal.dart';
import 'session_absence_refusal_words.dart';
import 'session_course_refusal_words.dart';
import 'session_fee_refusal_words.dart';
import 'session_leader_refusal_words.dart';
import 'session_room_refusal_words.dart';
import 'session_timetable_refused_fields.dart';

void registerSessionRefusals() {
  FeatureRefusals.register(_sessionWords);
  FeatureRefusals.register(_saleWords);
  FeatureRefusals.register(_feeWords);
  FeatureRefusals.register(_absenceWords);
}

/// A sale refused because the business writes no invoices to customers; any other invoice refusal is not the studio's.
String? _saleWords(AppLocalizations l10n, String code, String? details) =>
    code == DkCode.dki01 && details == saleInvoicesOffReason ? l10n.sessionSaleInvoicesOff : null;

/// A fee rule, a fee statement or the invoice linked to one refused.
String? _feeWords(AppLocalizations l10n, String code, String? details) =>
    code == DkCode.dko18 ? sessionFeeRefusalWords(l10n, details) : null;

/// An absence refused: asked for, reported or changed.
String? _absenceWords(AppLocalizations l10n, String code, String? details) =>
    code == DkCode.dko19 ? absenceRefusalWords(l10n, details) : null;

/// The words for a sale, or a pass handed out, that the server refuses.
String _passSaleWords(AppLocalizations l10n, String? details) => switch (_reasonOf(details)) {
  _saleCurrency => l10n.refusalSessionSaleCurrency,
  _creditReason || _grantReason => l10n.refusalSessionSaleReason,
  // the longest reason the server keeps with a pass
  _reasonTooLong => l10n.deskTaskReasonTooLong(deskTaskReasonMax),
  _holderRequired => l10n.refusalSessionSaleHolder, // #4578: a pass rung up at the till without a customer
  _holderLeft => l10n.refusalSessionSaleHolderLeft,
  _wholeUnits => l10n.refusalSessionSaleWhole,
  _subscriptionUnknown || _subscriptionOver => l10n.refusalSubscriptionNotEnded,
  _ => l10n.refusalSessionSaleRefused,
};

String? _sessionWords(AppLocalizations l10n, String code, String? details) => switch (code) {
  // who leads a class, or its places on one date; any other rule of the model after them
  DkCode.dko01 => sessionLeaderRefusalWords(l10n, details) ?? _ruleWords(l10n, details),
  DkCode.dko02 => _takenWords(l10n, details),
  DkCode.dko03 => l10n.refusalSessionNothingToTake,
  DkCode.dko07 => _passSaleWords(l10n, details),
  DkCode.dko04 => _holdingWords(l10n, details),
  DkCode.dko05 => l10n.refusalSessionEntryChanged,
  // #3636 (1167): a class taken off the timetable cannot move with its people
  DkCode.dko06 => _bookedWords(l10n, details),
  // #3632 (1078): a booking refused, the reason naming why; a cancellation refused; a request id reused
  DkCode.dko08 => _bookingWords(l10n, details),
  // a request withdrawn once it was answered is said so; any other is unknown
  DkCode.dko09 => SessionRefusal.of(DkCode.dko09, details).reason == SessionBookingRefusal.requestDecided
      ? l10n.refusalSessionRequestDecided
      : l10n.refusalSessionCancelUnknown,
  DkCode.dko10 => l10n.refusalSessionRequestReused,
  DkCode.dko11 => l10n.refusalSessionSubscriptionMoved,
  // #3635 (1097): a roster, a check-in or an attendance mark refused, the reason naming why
  DkCode.dko14 => _rosterWords(l10n, details),
  // #4690 (shared-room guard): the room's place, or a place above or below it, is booked then
  // or a practitioner's reservation, or a block, holds the room
  DkCode.dko15 => details == _roomReserved ? l10n.refusalSessionRoomReserved : l10n.refusalSessionRoomPlaceBooked,
  // a room reservation refused, or its cancelling
  DkCode.dko17 => sessionRoomRefusalWords(l10n, details),
  _ => null,
};

/// The room, the practitioner, or someone else who leads the class is occupied or away at that time, has too short a way,
/// or is not for this activity or engagement. A reason nobody knows here says only that it does not fit then.
String _takenWords(AppLocalizations l10n, String? details) =>
    takenRefusalWords(l10n, details) ??
    absenceMeetsClassWords(l10n, details) ??
    sessionLeaderRefusalWords(l10n, details) ??
    l10n.refusalSessionDoesNotFit;

/// A change of what a person holds refused (1073, 1250): a freeze, or the desk's give-back of a session.
String _holdingWords(AppLocalizations l10n, String? details) => switch (_reasonOf(details)) {
  _freezeOverlap => l10n.refusalSessionFreezeOverlap,
  _freezeInThePast => l10n.refusalSessionFreezePast,
  _givenBack => l10n.refusalSessionGiveBackDone,
  _revoked => l10n.refusalSessionGiveBackRevoked,
  _upcoming => l10n.refusalSessionGiveBackUpcoming,
  _useUnknown || _giveBackShape => l10n.refusalSessionGiveBackRefused,
  _ => l10n.refusalSessionFreezeRefused,
};

/// What became of a booked class refused (1167): a class taken off cannot move.
String _bookedWords(AppLocalizations l10n, String? details) => switch (details) {
  _bookedMoveRemoved => l10n.refusalSessionBookedMoveRemoved,
  _ => l10n.refusalSessionBookedChangeWaits,
};

/// A booking refused (1078): the reason the detail names.
String _bookingWords(AppLocalizations l10n, String? details) {
  final reason = SessionRefusal.of(DkCode.dko08, details).reason;
  return courseBookingWords(l10n, reason, details) ??
      _purchaseWords(l10n, reason, details) ??
      _reassignWords(l10n, reason) ??
      _moveWords(l10n, reason) ??
      _requestWords(l10n, reason, details) ??
      _placeWords(l10n, reason, details);
}

/// A class joined on request refused, sending, deciding or booking it, in the words the people involved read; null for
/// any other reason.
String? _requestWords(AppLocalizations l10n, SessionBookingRefusal reason, String? details) => switch (reason) {
  SessionBookingRefusal.requestNeeded => l10n.refusalSessionRequestNeeded,
  SessionBookingRefusal.requestDirect => l10n.refusalSessionRequestDirect,
  SessionBookingRefusal.requestsClosed => l10n.refusalSessionRequestsClosed(
    _detailNumber(details, 'hours') ?? SettingDefaults.sessionsRequestCloseHours,
  ),
  SessionBookingRefusal.alreadyBooked => l10n.refusalSessionRequestBooked,
  SessionBookingRefusal.requestWaiting => l10n.refusalSessionRequestWaiting,
  SessionBookingRefusal.messageTooLong => l10n.refusalSessionRequestMessageLong(
    _detailNumber(details, 'max') ?? SettingDefaults.sessionsRequestMessageMax,
  ),
  SessionBookingRefusal.ownRequest => l10n.refusalSessionRequestOwn,
  SessionBookingRefusal.requestDecided => l10n.refusalSessionRequestDecided,
  SessionBookingRefusal.requestFull => l10n.refusalSessionRequestFull,
  SessionBookingRefusal.reasonTooLong => l10n.refusalSessionRequestReasonLong(
    _detailNumber(details, 'max') ?? declineReasonMax,
  ),
  _ => null,
};

/// The desk's reassignment of an appointment refused: the practitioner does not give the service, is not free then, or
/// no room is free then; null for any other reason. The desk's form names the practitioner and the time itself.
String? _reassignWords(AppLocalizations l10n, SessionBookingRefusal reason) => switch (reason) {
  SessionBookingRefusal.notDelivered => l10n.refusalSessionNotDelivered,
  SessionBookingRefusal.practitionerBusy => l10n.refusalSessionPractitionerBusy,
  SessionBookingRefusal.noRoom => l10n.refusalSessionNoRoom,
  _ => null,
};

/// A booking not given another time or date: it is none that moves, it is too late for it, the date is one of another
/// class, or the place is invoiced; null for any other reason.
String? _moveWords(AppLocalizations l10n, SessionBookingRefusal reason) => switch (reason) {
  SessionBookingRefusal.notMovable => l10n.refusalSessionAppointmentNotMovable,
  SessionBookingRefusal.tooLate => l10n.refusalSessionAppointmentTooLate,
  SessionBookingRefusal.otherClass => l10n.refusalSessionOtherClass,
  SessionBookingRefusal.placeInvoiced => l10n.refusalSessionPlaceInvoiced,
  _ => null,
};

/// A class place bought refused: the person's unpaid places, this class held already, a held place let go a moment ago,
/// a business selling to its clients only, or a buyer the invoice cannot name; null for any other reason.
String? _purchaseWords(AppLocalizations l10n, SessionBookingRefusal reason, String? details) => switch (reason) {
  SessionBookingRefusal.tooManyUnpaid => l10n.refusalSessionTooManyUnpaid(
    _detailNumber(details, 'max') ?? SettingDefaults.sessionsClassMaxUnpaidPurchases,
  ),
  SessionBookingRefusal.purchasePending => l10n.refusalSessionPurchasePending,
  SessionBookingRefusal.purchaseCooldown => l10n.refusalSessionPurchaseCooldown(
    _detailNumber(details, 'minutes') ?? SettingDefaults.sessionsClassReholdCooldownMinutes,
  ),
  SessionBookingRefusal.guestPurchaseOff => l10n.refusalSessionGuestPurchaseOff,
  SessionBookingRefusal.withdrawClosed => l10n.refusalWithdrawClosed,
  SessionBookingRefusal.withdrawDatedClass => l10n.withdrawDated,
  SessionBookingRefusal.withdrawEnded => l10n.refusalWithdrawEnded,
  SessionBookingRefusal.buyerIncomplete => classBuyerMissingText(l10n, [
    for (final field in ClassBuyerField.values)
      if ((details ?? '').contains('"${field.name}"')) field,
  ]),
  _ => null,
};

/// What the invoice of a class pass still needs, naming each of [missing] as its field is labelled.
String classBuyerMissingText(AppLocalizations l10n, List<ClassBuyerField> missing) => l10n.classBuyBuyerMissing([
  for (final field in missing)
    switch (field) {
      ClassBuyerField.name => l10n.classBuyBuyerName,
      ClassBuyerField.street => l10n.personalInfoStreet,
      ClassBuyerField.city => l10n.personalInfoCity,
      ClassBuyerField.country => l10n.workspaceCountryLabel,
    },
].join(', '));

/// A place refused for any other reason the detail names.
String _placeWords(AppLocalizations l10n, SessionBookingRefusal reason, String? details) => switch (reason) {
  SessionBookingRefusal.notOpen => l10n.refusalSessionBookingNotOpen,
  SessionBookingRefusal.closed => l10n.refusalSessionBookingClosed,
  SessionBookingRefusal.full || SessionBookingRefusal.waitingClosed => l10n.refusalSessionBookingFull,
  SessionBookingRefusal.tooMany => l10n.refusalSessionBookingTooMany,
  SessionBookingRefusal.clash => l10n.refusalSessionBookingClash,
  SessionBookingRefusal.paymentNeeded => l10n.refusalSessionBookingPaymentNeeded,
  SessionBookingRefusal.notAllowed => l10n.refusalSessionBookingNotAllowed,
  SessionBookingRefusal.offerExpired => l10n.refusalSessionOfferExpired,
  SessionBookingRefusal.taken => l10n.refusalSessionAppointmentTaken,
  SessionBookingRefusal.depositUnsupported => l10n.refusalSessionDepositUnsupported,
  SessionBookingRefusal.depositTooLate => l10n.refusalSessionDepositTooLate,
  SessionBookingRefusal.depositPending => l10n.refusalSessionDepositPending(
    int.tryParse(RegExp(r'"max":\s*(\d+)').firstMatch(details ?? '')?.group(1) ?? '') ??
        SettingDefaults.sessionsAppointmentMaxUnpaidDeposits,
  ),
  SessionBookingRefusal.ownOnly => l10n.refusalSessionOwnOnly,
  SessionBookingRefusal.clientName => l10n.refusalSessionClientName,
  SessionBookingRefusal.compensation => l10n.refusalSessionCompensation,
  SessionBookingRefusal.notBookable => l10n.refusalSessionBookingNotBookable,
  // a reason this app does not know; the purchase, request, reassignment and move reasons are answered above
  _ => causeUnknown(l10n, l10n.sessionRosterFailed),
};

/// The number the refusal's detail names under [key], when it names one.
int? _detailNumber(String? details, String key) =>
    int.tryParse(RegExp('"$key":\\s*(\\d+)').firstMatch(details ?? '')?.group(1) ?? '');

/// A roster command refused (1097): the reason the detail names.
String _rosterWords(AppLocalizations l10n, String? details) => switch (SessionRosterRefusal.ofDetails(details)) {
  SessionRosterRefusal.unknown => l10n.refusalSessionRosterUnknown,
  SessionRosterRefusal.closed => l10n.refusalSessionRosterClosed,
  SessionRosterRefusal.notHeld => l10n.refusalSessionRosterNotHeld,
  SessionRosterRefusal.tooEarly => l10n.refusalSessionRosterTooEarly,
  SessionRosterRefusal.notBooked => l10n.refusalSessionRosterNotBooked,
  SessionRosterRefusal.notFromMe => l10n.refusalSessionRosterNotFromMe,
  SessionRosterRefusal.markedAbsent => l10n.refusalSessionRosterMarkedAbsent,
  SessionRosterRefusal.badgeUnknown => l10n.refusalSessionRosterBadgeUnknown,
  SessionRosterRefusal.noBooking => l10n.refusalSessionRosterNoBooking,
  SessionRosterRefusal.span => l10n.refusalSessionRosterSpan,
  SessionRosterRefusal.reviewed => l10n.refusalSessionRosterReviewed,
  SessionRosterRefusal.notNoShow => l10n.refusalSessionRosterNotNoShow,
  SessionRosterRefusal.notClosed => l10n.refusalSessionRosterNotClosed,
  SessionRosterRefusal.notScheduled => l10n.refusalSessionSubstituteNotScheduled,
  SessionRosterRefusal.started => l10n.refusalSessionSubstituteStarted,
  SessionRosterRefusal.asked => l10n.refusalSessionSubstituteAsked,
  SessionRosterRefusal.note => l10n.refusalSessionSubstituteNote,
  SessionRosterRefusal.notAssigned => l10n.refusalSessionNoteNotAssigned,
  SessionRosterRefusal.settled => l10n.refusalRosterPlaceSettled,
  SessionRosterRefusal.nothingOpen => l10n.refusalRosterNothingOpen,
  SessionRosterRefusal.purchaseRunning => l10n.refusalRosterPurchaseRunning,
  SessionRosterRefusal.courseNoPass => l10n.refusalCourseNoPass,
  SessionRosterRefusal.refused => causeUnknown(l10n, l10n.sessionRosterFailed),
};

String _ruleWords(AppLocalizations l10n, String? details) => switch (details) {
  _roomRequired => l10n.refusalSessionRoomRequired,
  _roomTooSmall => l10n.refusalSessionRoomTooSmall,
  _appointmentCapacity => l10n.refusalSessionAppointmentCapacity,
  _practitionerService => l10n.refusalSessionPractitionerService,
  _serviceNotOffered => l10n.refusalSessionServiceNotOffered,
  _memberLinkElsewhere => l10n.refusalSessionMemberLink,
  _consentSelfOnly => l10n.refusalSessionConsent,
  _appointmentNotTimetabled => l10n.refusalSessionAppointmentNotTimetabled,
  _courseSeriesRequired => l10n.refusalSessionCourseSeriesRequired,
  _sharedRoomPending => l10n.refusalSessionSharedRoomPending,
  _closedDay => l10n.refusalSessionClosedDay,
  _alreadyCopied => l10n.refusalSessionAlreadyCopied,
  _bookedUnknown => l10n.refusalSessionBookedUnknown,
  _ => _engagementWords(l10n, details) ??
      firstClassRefusalWords(l10n, details) ??
      courseRuleWords(l10n, details) ??
      _dateWords(l10n, details) ??
      l10n.refusalSessionRule,
};

/// Why the engagement of a practitioner is refused, or null for another rule.
String? _engagementWords(AppLocalizations l10n, String? details) => switch (details) {
  _memberNotEmployee => l10n.refusalSessionNotAnEmployee,
  _employeeWithoutTerms => l10n.refusalSessionEmployeeWithoutTerms,
  _supplierElsewhere => l10n.refusalSessionSupplierElsewhere,
  _engagementOverlap => l10n.refusalSessionEngagementOverlap,
  _engagementLink => l10n.refusalSessionEngagementLink,
  _engagementDates => l10n.refusalSessionEngagementDates,
  _engagementNotInForce => l10n.refusalSessionEngagementNotInForce,
  _engagementFrozen => l10n.refusalSessionEngagementFrozen,
  _engagementRooms => l10n.refusalSessionEngagementRooms,
  _engagementHours => l10n.refusalSessionEngagementHours,
  _ => null,
};

/// A change of one date, or of every week from it, refused: it is no date of the class, or the change is more than the
/// dates before can stay without, or its class has begun or would be given at an hour that is over; null for any other rule.
String? _dateWords(AppLocalizations l10n, String? details) => switch (details) {
  _notARecurrence => l10n.refusalSessionNotARecurrence,
  _classBegun => l10n.refusalSessionClassBegun,
  _hourOver => l10n.refusalSessionHourOver,
  _fromChangesMore => l10n.refusalSessionFromChangesMore,
  _ => null,
};

/// The reason a refusal's detail names (`{"reason": "..."}`, 1073), or null.
String? _reasonOf(String? details) => RegExp(r'"reason":\s*"(\w+)"').firstMatch(details ?? '')?.group(1);

// the details 1065 raises, as the server writes them
// a session on a room reserved then
const _roomReserved = 'room_reserved';
const _roomRequired = 'room_required';
const _roomTooSmall = 'room_too_small'; // #4804 (1179): more places than the room holds
const _appointmentCapacity = 'appointment_capacity';
const _practitionerService = 'practitioner_service';
const _serviceNotOffered = 'service_not_offered';
const _memberLinkElsewhere = 'member_link_elsewhere';
const _consentSelfOnly = 'consent_self_only';
// the reasons of a refused freeze 1073 raises
const _freezeOverlap = 'overlap';
const _freezeInThePast = 'in_the_past';
const _givenBack = 'given_back';
const _revoked = 'revoked';
const _upcoming = 'upcoming';
const _useUnknown = 'use_unknown';
const _giveBackShape = 'give_back_shape';
// the reasons of a refused sale or grant 1075 raises
const _subscriptionUnknown = 'subscription_unknown';
const _subscriptionOver = 'not_now';
const _saleCurrency = 'currency';
const _creditReason = 'credit_reason';
const _reasonTooLong = 'reason_too_long';
const _grantReason = 'grant_reason';
// #4578 -- the counter's (1077)
const _holderRequired = 'holder_required';
const _holderLeft = 'holder_left';
const _wholeUnits = 'whole_units';
// and those 1074 raises
const _appointmentNotTimetabled = 'appointment_not_timetabled';
const _courseSeriesRequired = 'course_series_required';
const _sharedRoomPending = 'shared_room_pending';
const _notARecurrence = 'not_a_recurrence';
// a class changed from a date on in more than a single date can keep
const _fromChangesMore = 'from_changes_more';
// one date of a class that has begun, or that would come to an hour that is over
const _classBegun = 'class_begun';
const _hourOver = 'hour_over';
const _closedDay = 'closed_day';
// #3636 -- and 1095: a session copied into a date it was already copied into
const _alreadyCopied = 'already_copied';
// #3636 -- and 1167: what becomes of a booked class
const _bookedMoveRemoved = 'booked_move_removed';
const _bookedUnknown = 'booked_unknown';
// #4352 -- and 1184: a practitioner's engagement refused, the detail naming why
const _memberNotEmployee = 'member_not_employee';
// and with the employees feature on: no terms of employment in force on the engagement's first day
const _employeeWithoutTerms = 'employee_without_terms';
const _supplierElsewhere = 'supplier_elsewhere';
const _engagementOverlap = 'engagement_overlap';
const _engagementLink = 'engagement_link';
const _engagementDates = 'engagement_dates';
// and a session's engagement: one ended by its day or of another practitioner, or a completed session's changed
const _engagementNotInForce = 'engagement_not_in_force';
const _engagementFrozen = 'engagement_frozen';
// and its own rooms or hours: a room that is not in use here, or hours that meet or end before they start
const _engagementRooms = 'engagement_rooms';
const _engagementHours = 'engagement_hours';
