// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the projects screens say a length of time: "16 h", and under the time field how the typed text was read.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project_time.dart';

/// [minutes] in hours ("7.5 h"), or in minutes and in hours and minutes where two decimals would not be exact ("10 min", "1 h 10 min").
String projectTimeText(AppLocalizations l10n, AppFormat format, int minutes) {
  // three minutes are exactly 0.05 h, so only multiples of three have an exact two-decimal form
  if (minutes % 3 == 0) return l10n.projectsHours(format.number(minutes / 60));
  if (minutes < 60) return l10n.projectsMinutes('$minutes');
  return l10n.projectsHoursMinutes(format.number(minutes ~/ 60), '${minutes % 60}');
}

/// How the time field reads [text]: "2 days = 16 h" for days, "= 1.5 h" otherwise, and examples while it is empty or
/// not understood.
String projectTimeReading(AppLocalizations l10n, AppFormat format, String text) {
  final minutes = readProjectMinutes(text);
  if (minutes == null) return l10n.projectsTimeHint;
  final time = projectTimeText(l10n, format, minutes);
  if (!writtenInDays(text)) return l10n.projectsTimeRead(time);
  final days = minutes / (projectDayHours * 60);
  return l10n.projectsTimeReadDays(days, format.number(days), time);
}
