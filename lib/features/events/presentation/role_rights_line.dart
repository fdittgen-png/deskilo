// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The entry of a change of what a role may do, in words: whose role, what was added and what was taken away, with the names the
// roles page has for them.
import '../../../core/l10n/right_names.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/role_rights_change_from_json.dart';
import '../domain/workspace_event.dart';
import 'event_lines.dart' show roleNameIn;

/// The lines of [event], a change of a role's rights by [actor]: a sentence naming the role, then what was added, what was taken
/// away and whether the role is in use. Null for an entry that does not say it, which keeps its general line.
String? roleRightsLine(AppLocalizations l10n, WorkspaceEvent event, String actor) {
  final change = RoleRightsChange.fromPayload(event.payload);
  if (change == null) return null;
  final role = switch (change.kind) {
    ChangedRole.own => roleNameIn(change.names, l10n.localeName, change.role),
    ChangedRole.coOwner => l10n.memberCoOwnerChip,
    ChangedRole.admin => l10n.roleAdmin,
    ChangedRole.member => l10n.baseRoleUser,
    ChangedRole.unknown => change.role,
  };
  return [
    if (change.isNew) l10n.eventRoleDefined(actor, role) else l10n.eventRoleRightsChanged(actor, role),
    if (change.added.isNotEmpty) l10n.eventRoleRightsAdded(_names(l10n, change.added)),
    if (change.removed.isNotEmpty) l10n.eventRoleRightsTaken(_names(l10n, change.removed)),
    if (change.putInUse) l10n.eventRoleInUse,
    if (change.putAside) l10n.eventRolePutAside,
  ].join('\n');
}

/// [rights] by the names the roles page has for them; one this app does not know yet stays as it is written.
String _names(AppLocalizations l10n, List<String> rights) => [for (final right in rights) rightName(l10n, right) ?? right].join(', ');
