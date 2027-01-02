// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How an entry about a changed membership reads: a pause with the person and its days, so that the member knows from when and
// until when without opening anything.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/event_payload_from_json.dart';
import '../domain/workspace_event.dart';
import 'event_labels.dart';
import 'event_person_name.dart';

/// The line of a pause; the plain line of the event's type for any other change, and where no date can be written. A pause
/// that waits or was refused is said as asked for, never as in force; one that was planned and does not come, as that.
String memberStatusLine(AppLocalizations l10n, WorkspaceEvent event, Map<String, String> names, AppFormat? format) {
  if (format == null) return eventFallbackLine(l10n, event);
  final name = eventPersonName(l10n, names, event.subjectMemberId);
  if (event.calledOffPause case final from?) return l10n.eventMemberPauseCalledOff(name, format.date(from));
  final days = event.pauseDays;
  if (days == null) return eventFallbackLine(l10n, event);
  final from = switch (days.from) {
    final first? => format.date(first),
    // a pause from the moment it was made names no day of its own
    null => format.date(event.createdAt),
  };
  final until = days.until == null ? null : format.date(days.until!);
  final holds = event.status == EventStatus.applied || event.status == EventStatus.confirmed;
  return switch ((holds, until)) {
    (true, final last?) => l10n.eventMemberPaused(name, from, last),
    (true, null) => l10n.eventMemberPausedOpen(name, from),
    (false, final last?) => l10n.eventMemberPauseAsked(name, from, last),
    (false, null) => l10n.eventMemberPauseAskedOpen(name, from),
  };
}
