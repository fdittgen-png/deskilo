// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A length of work in words: "16 h". The projects pages and the request about a member's time say it alike.
import '../../l10n/app_localizations.dart';
import '../i18n/app_format.dart';

/// [minutes] as people say them: "5 h", "5 h 30 min", "45 min"; no time at all is "0 h".
String projectTimeText(AppLocalizations l10n, AppFormat format, int minutes) => switch ((minutes ~/ 60, minutes % 60)) {
  (final hours, 0) => l10n.projectsHours(format.number(hours)),
  (0, final rest) => l10n.projectsMinutes('$rest'),
  (final hours, final rest) => l10n.projectsHoursMinutes(format.number(hours), '$rest'),
};
