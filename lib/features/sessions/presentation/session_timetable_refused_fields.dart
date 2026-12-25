// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of what the server refuses of a class made with its days.
import '../../../l10n/app_localizations.dart';
import '../domain/timetable_field_refusal.dart';

/// The words of a refusal of a class made with its days, or null for another rule.
String? firstClassRefusalWords(AppLocalizations l10n, String? details) => switch (TimetableFieldRefusal.of(details)) {
  TimetableFieldRefusal.classMalformed => l10n.refusalClassMalformed,
  TimetableFieldRefusal.weekdays => l10n.refusalClassWeekdays,
  TimetableFieldRefusal.teacherUnknown => l10n.refusalClassTeacherUnknown,
  TimetableFieldRefusal.ownNameMissing => l10n.refusalClassOwnNameMissing,
  _ => null,
};
