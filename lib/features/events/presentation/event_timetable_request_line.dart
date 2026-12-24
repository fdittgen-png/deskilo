// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../l10n/app_localizations.dart';
import '../domain/session_notice_from_json.dart';
import '../domain/workspace_event.dart';
import 'event_person_name.dart';

/// What somebody who works here asks for, as the people who decide read it: a late check-in or a substitute for a class, a
/// room, or time away. When it is stands beside the line. An absence names the person who will be away, also when somebody
/// else asked for them, and no reason: the event has none.
String timetableRequestLine(AppLocalizations l10n, WorkspaceEvent event, String actor, Map<String, String> names) =>
    switch (event.type) {
      EventType.sessionLateCheckIn => l10n.eventSessionLateCheckInLine(actor, lateCheckInServiceOf(event)),
      EventType.sessionSubstitute => l10n.eventSessionSubstituteLine(actor, lateCheckInServiceOf(event)),
      EventType.sessionRoomReservation => l10n.eventSessionRoomReservationLine(actor, reservedRoomOf(event)),
      _ => l10n.eventMemberAbsenceLine(eventPersonName(l10n, names, event.subjectMemberId)),
    };
