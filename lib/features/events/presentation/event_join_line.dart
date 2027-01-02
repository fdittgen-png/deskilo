// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a request to join reads: always with the person, so that several requests that wait never read the same.
import '../../../l10n/app_localizations.dart';
import '../domain/event_payload_from_json.dart';
import '../domain/workspace_event.dart';
import 'event_person_name.dart';

/// The line of a member who joins. For a member of another house of the organisation it says from where, and whether this
/// house's welcome decided it (#4008). Who used the code of an administrator is said to become one.
String memberJoinLine(AppLocalizations l10n, WorkspaceEvent event, String actor, Map<String, String> names) {
  final from = event.joinedFrom;
  if (from == null) {
    final name = eventPersonName(l10n, names, event.subjectMemberId);
    return event.joinsAsAdmin ? l10n.eventMemberJoinAdmin(name) : l10n.eventMemberJoinOf(name);
  }
  return event.houseWelcomed ? l10n.eventHouseJoinWelcomed(actor, from) : l10n.eventHouseJoinAsked(actor, from);
}
