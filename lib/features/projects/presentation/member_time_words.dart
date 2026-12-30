// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a member's own time says on the page and in its form.
import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/text/text_limits.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../core/trace/guarded.dart' show guardedFailureText;
import '../../../core/ui/kit/status_chip.dart';
import '../../../l10n/app_localizations.dart';
import '../application/member_time_refusal.dart';
import '../domain/member_time.dart';
import 'project_time_words.dart';
import 'project_words.dart';

/// How far a time is, and the tone it is said in.
(String, StatusTone) memberTimeStateText(AppLocalizations l10n, MemberTimeState state) => switch (state) {
  MemberTimeState.awaiting => (l10n.eventOutcomePending, StatusTone.info),
  MemberTimeState.returned => (l10n.memberTimeReturned, StatusTone.warn),
  MemberTimeState.posted => (l10n.quoteStatusAccepted, StatusTone.ok),
  MemberTimeState.unknown => (l10n.memberTimeStateUnknown, StatusTone.info),
};

/// The project, the day, the hour and the length of a time or an event; [project] is null for one the member left.
String memberTimeLine(
  AppLocalizations l10n,
  AppFormat format,
  WorkspaceCalendar? calendar,
  MemberProject? project,
  MemberTimeSpan span,
) => [
  if (project != null) project.title,
  format.date(DateTime.parse(span.day)),
  if (span.at case final at?) format.wallTime(projectWall(calendar, at)),
  projectTimeText(l10n, format, span.minutes),
].join(' · ');

/// What is wrong with [field] of the form.
String memberTimeProblemText(AppLocalizations l10n, MemberTimeField field, MemberTimeProblem problem) =>
    switch (problem) {
      MemberTimeProblem.missing when field == MemberTimeField.project => l10n.projectsChooseProject,
      MemberTimeProblem.missing => l10n.projectsRequired,
      MemberTimeProblem.unread => l10n.projectsTimeUnread,
      MemberTimeProblem.tooLarge => l10n.memberTimeTooLarge,
      MemberTimeProblem.tooLong => l10n.projectsTooLong(TextLimits.projectTimeWords),
      MemberTimeProblem.inFuture => l10n.memberTimeInFuture,
      MemberTimeProblem.outsideProject => l10n.projectsDayOutside,
      MemberTimeProblem.closed => l10n.memberTimeClosed,
      MemberTimeProblem.noSuchHour => l10n.projectsTimeInvalid,
    };

/// Why an act on a member's time failed with [error]. It never names a rate, only that one is missing; who [joins] projects
/// by themselves is asked for it and not sent to anybody.
String memberTimeFailureText(AppLocalizations l10n, Object error, {bool joins = false}) => switch (error) {
  _ when writeMayBeSaved(error) => l10n.projectsNoAnswer,
  _ when memberTimeWithoutRate(error) && joins => l10n.memberTimeNoRateOwn,
  _ when memberTimeWithoutRate(error) => l10n.memberTimeNoRate,
  _ when memberTimeDecided(error) => l10n.memberTimeDecided,
  _ when memberTimeWaits(error) => l10n.memberTimeWaits,
  _ when memberTimeNotTheirs(error) => l10n.memberTimeNotTheirs,
  _ => guardedFailureText(l10n, error, otherwise: l10n.memberTimeNotSaved),
};
