// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a refused room reservation and of a refused move or cancelling of one (DKO17), with the values the server names.
import '../../../core/failure/problem_report.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_room_refusal.dart';

/// What the refusal the server's [details] name says to the person who reserved, moved or cancelled.
String sessionRoomRefusalWords(AppLocalizations l10n, String? details) {
  final r = SessionRoomRefusal.of(details);
  return switch (r.reason) {
    SessionRoomRefusalReason.roomTaken => _takenWords(l10n, r),
    SessionRoomRefusalReason.hours => l10n.refusalSessionRoomReserveHours(r.from, r.until),
    SessionRoomRefusalReason.ownWorkClosed => l10n.refusalSessionRoomReserveOwnWorkClosed,
    SessionRoomRefusalReason.tooLate => _noticeWords(l10n, r.number('minutes')),
    SessionRoomRefusalReason.tooEarly => l10n.refusalSessionRoomReserveTooEarly(r.number('days')),
    SessionRoomRefusalReason.tooShort => l10n.refusalSessionRoomReserveTooShort(r.number('minutes')),
    SessionRoomRefusalReason.tooLong => l10n.refusalSessionRoomReserveTooLong(r.number('minutes')),
    SessionRoomRefusalReason.notOwn => l10n.refusalSessionRoomReserveNotOwn,
    SessionRoomRefusalReason.past => l10n.refusalSessionRoomReservePast,
    SessionRoomRefusalReason.times => l10n.refusalSessionRoomReserveTimes,
    SessionRoomRefusalReason.note => l10n.refusalSessionRoomReserveNoteLong(r.number('max')),
    SessionRoomRefusalReason.roomUnknown ||
    SessionRoomRefusalReason.practitionerUnknown ||
    SessionRoomRefusalReason.unknown => l10n.refusalSessionRoomReserveUnknown,
    SessionRoomRefusalReason.peopleBooked => l10n.refusalSessionRoomReservePeopleBooked(r.number('people')),
    SessionRoomRefusalReason.cancelClosed => l10n.refusalSessionRoomReserveCancelClosed(r.number('hours')),
    SessionRoomRefusalReason.notLive => l10n.refusalSessionRoomReserveNotLive,
    SessionRoomRefusalReason.over => l10n.refusalSessionRoomReserveOver,
    SessionRoomRefusalReason.noHirePrice => l10n.refusalSessionRoomNoHirePrice,
    SessionRoomRefusalReason.noBillingCustomer => l10n.refusalSessionRoomNoBillingCustomer,
    SessionRoomRefusalReason.noHireService => l10n.refusalSessionRoomNoHireService,
    SessionRoomRefusalReason.serviceUnknown => l10n.refusalSessionRoomServiceUnknown,
    SessionRoomRefusalReason.hireNotDue => l10n.refusalSessionRoomHireNotDue,
    SessionRoomRefusalReason.customerUnknown => l10n.refusalSessionRoomCustomerUnknown,
    SessionRoomRefusalReason.shape ||
    SessionRoomRefusalReason.purpose ||
    SessionRoomRefusalReason.other => _generalWords(l10n, r.reason),
  };
}

/// A request the room does not take as it is, or a refusal whose reason this app does not know.
String _generalWords(AppLocalizations l10n, SessionRoomRefusalReason reason) => reason == SessionRoomRefusalReason.other
    ? causeUnknown(l10n, l10n.refusalSessionRoomReserveOther)
    : l10n.refusalSessionRoomReserveRefused;

/// What holds the room, and from when to when.
String _takenWords(AppLocalizations l10n, SessionRoomRefusal r) => switch (r.by) {
  RoomHeldBy.classSession => l10n.refusalSessionRoomReserveTakenClass(r.from, r.until),
  RoomHeldBy.appointment => l10n.refusalSessionRoomReserveTakenAppointment(r.from, r.until),
  RoomHeldBy.reservation => l10n.refusalSessionRoomReserveTakenReservation(r.from, r.until),
  RoomHeldBy.booking => l10n.refusalSessionRoomReserveTakenBooking(r.from, r.until),
};

/// The notice a room asks for: in hours when it is whole hours, else in minutes.
String _noticeWords(AppLocalizations l10n, int minutes) => minutes >= 60 && minutes % 60 == 0
    ? l10n.refusalSessionRoomReserveTooLateHours(minutes ~/ 60)
    : l10n.refusalSessionRoomReserveTooLateMinutes(minutes);
