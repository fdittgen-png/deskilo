// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the projects screens say a length of time: "16 h", and under the time field how the typed text was read.
import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/project_time_labels.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project_time.dart';

export '../../../core/l10n/project_time_labels.dart';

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
