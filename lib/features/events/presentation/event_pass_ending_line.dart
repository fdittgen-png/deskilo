// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3639 -- the line of the notice that a person's pass ends soon: which pass, by the name it was sold under, and its last
// day, a calendar date of the business written as the page writes dates.
import '../../../core/i18n/app_format.dart' show AppFormat;
import '../../../l10n/app_localizations.dart';
import '../domain/session_notice_from_json.dart';
import '../domain/workspace_event.dart';

/// The line of a `session_pass_ending` [event]: the pass and its last day written by [format], or the pass alone when
/// there is no format or the payload names no day.
String passEndingLine(AppLocalizations l10n, WorkspaceEvent event, AppFormat? format) {
  final pass = noticePassNameOf(event);
  return switch ((format, noticePassEndOf(event))) {
    // a calendar date, never an instant: no time zone moves it
    (final f?, final end?) => l10n.eventSessionPassEnding(pass, f.calendarDay(end)),
    _ => l10n.eventSessionPassEndingSoon(pass),
  };
}
