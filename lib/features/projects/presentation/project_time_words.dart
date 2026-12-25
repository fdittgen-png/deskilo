// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the projects screens say a length of time: "16 h", and under the time field how the typed text was read.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project_time.dart';

/// [minutes] as people say them: "5 h", "5 h 30 min", "45 min"; no time at all is "0 h".
String projectTimeText(AppLocalizations l10n, AppFormat format, int minutes) => switch ((minutes ~/ 60, minutes % 60)) {
  (final hours, 0) => l10n.projectsHours(format.number(hours)),
  (0, final rest) => l10n.projectsMinutes('$rest'),
  (final hours, final rest) => l10n.projectsHoursMinutes(format.number(hours), '$rest'),
};

/// How the time field reads [text]: "2 days = 16 h" for days, "= 1 h 30 min" otherwise, and examples while it is empty or
/// not understood.
String projectTimeReading(AppLocalizations l10n, AppFormat format, String text) {
  final minutes = readProjectMinutes(text);
  if (minutes == null) return l10n.projectsTimeHint;
  final time = projectTimeText(l10n, format, minutes);
  if (!writtenInDays(text)) return l10n.projectsTimeRead(time);
  final days = minutes / (projectDayHours * 60);
  return l10n.projectsTimeReadDays(days, format.number(days), time);
}
