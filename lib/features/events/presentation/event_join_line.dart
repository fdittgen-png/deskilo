// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a request to join reads: always with the person, so that several requests that wait never read the same.
import '../../../l10n/app_localizations.dart';
import '../domain/event_payload_from_json.dart';
import '../domain/workspace_event.dart';
import 'event_person_name.dart';

/// The line of a member who joins. For a member of another house of the organisation it says from where, and whether this
/// house's welcome decided it (#4008).
String memberJoinLine(AppLocalizations l10n, WorkspaceEvent event, String actor, Map<String, String> names) {
  final from = event.payload['from_workspace_name'];
  if (from is! String) return l10n.eventMemberJoinOf(eventPersonName(l10n, names, event.subjectMemberId));
  return event.houseWelcomed ? l10n.eventHouseJoinWelcomed(actor, from) : l10n.eventHouseJoinAsked(actor, from);
}
