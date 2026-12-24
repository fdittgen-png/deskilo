// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Beside which field of the timetable's sheet a refusal of the server is said, and the words of those of a class made with
// its days.
import '../../../core/codes/dk_code.dart';
import '../../../l10n/app_localizations.dart';
import '../application/session_timetable_commands.dart' show TimetableRefusal;

/// The words of a refusal of a class made with its days, or null for another rule.
String? firstClassRefusalWords(AppLocalizations l10n, String? details) => switch (details) {
  'class_malformed' => l10n.refusalClassMalformed,
  'weekdays_malformed' => l10n.refusalClassWeekdays,
  'practitioner_unknown' => l10n.refusalClassTeacherUnknown,
  'practitioner_name_missing' => l10n.refusalClassOwnNameMissing,
  _ => null,
};

/// The field [refusal] is about; null where it is about the whole form.
String? timetableRefusedField(TimetableRefusal? refusal) => switch ((refusal?.code, refusal?.details)) {
  (DkCode.dko01, 'class_malformed' || 'service_not_offered') => 'service',
  (DkCode.dko01, 'weekdays_malformed') => 'weekdays',
  (DkCode.dko01, 'practitioner_unknown' || 'practitioner_name_missing' || 'practitioner_service') => 'practitioner',
  (DkCode.dko01, 'room_required') || (DkCode.dko02, 'room_taken') => 'room',
  (DkCode.dko01, 'room_too_small') => 'entryCapacity',
  (DkCode.dko02, _) => 'practitioner',
  _ => null,
};
