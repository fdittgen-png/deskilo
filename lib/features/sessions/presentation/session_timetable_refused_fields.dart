// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of what the server refuses of a class made with its days.
import '../../../l10n/app_localizations.dart';
import '../domain/timetable_field_refusal.dart';

/// Why a class or an appointment is not taken then (DKO02): what is occupied, or what the activity and the engagement of
/// who gives it do not allow. Null for a reason this app does not know.
String? takenRefusalWords(AppLocalizations l10n, String? details) => switch (TimetableFieldRefusal.of(details)) {
  TimetableFieldRefusal.teacherTaken => l10n.refusalSessionPractitionerTaken,
  TimetableFieldRefusal.teacherActivity => l10n.refusalSessionPractitionerActivity,
  TimetableFieldRefusal.travelShort => l10n.sessionPlannerTravelShort,
  TimetableFieldRefusal.roomTaken => l10n.refusalSessionRoomTaken,
  TimetableFieldRefusal.roomActivity => l10n.refusalSessionRoomActivity,
  TimetableFieldRefusal.roomEngagement => l10n.refusalSessionRoomEngagement,
  _ => null,
};

/// The words of a refusal of a class made with its days, or null for another rule.
String? firstClassRefusalWords(AppLocalizations l10n, String? details) => switch (TimetableFieldRefusal.of(details)) {
  TimetableFieldRefusal.classMalformed => l10n.refusalClassMalformed,
  TimetableFieldRefusal.weekdays => l10n.refusalClassWeekdays,
  TimetableFieldRefusal.teacherUnknown => l10n.refusalClassTeacherUnknown,
  TimetableFieldRefusal.ownNameMissing => l10n.refusalClassOwnNameMissing,
  _ => null,
};
