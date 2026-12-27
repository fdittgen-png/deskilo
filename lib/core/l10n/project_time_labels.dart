// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A length of work in words: "16 h". The projects pages and the request about a member's time say it alike.
import 'package:intl/intl.dart' show NumberFormat;

import '../../l10n/app_localizations.dart';
import '../i18n/app_format.dart';

/// [minutes] as people say them: "5 h", "5 h 30 min", "45 min"; no time at all is "0 h".
String projectTimeText(AppLocalizations l10n, AppFormat format, int minutes) => switch ((minutes ~/ 60, minutes % 60)) {
  (final hours, 0) => l10n.projectsHours(format.number(hours)),
  (0, final rest) => l10n.projectsMinutes('$rest'),
  (final hours, final rest) => l10n.projectsHoursMinutes(format.number(hours), '$rest'),
};

/// [minutes] as [projectTimeText] says them, for a cell of a table or a chart that knows only the language: "5 h 30 min".
/// "h" and "min" are signs of measure and read alike in every language of the app. A change may be below zero.
String projectTimeCell(num minutes, String locale) {
  final whole = minutes.round().abs();
  final hours = NumberFormat.decimalPattern(locale).format(whole ~/ 60), rest = whole % 60;
  final text = switch ((whole ~/ 60, rest)) {
    (_, 0) => '$hours h',
    (0, _) => '$rest min',
    _ => '$hours h $rest min',
  };
  return minutes.round() < 0 ? '-$text' : text;
}
