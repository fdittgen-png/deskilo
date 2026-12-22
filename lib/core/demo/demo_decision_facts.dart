// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's rule on one's own decisions reads of the open business: who can decide, by their roles and the roles of
// the business, and the amounts its settings hold; and the entry a decision taken alone leaves in the activity log.
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/workspace/domain/role_assignment.dart' show rolesHeldBy;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_roles_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import 'data/event_repository.dart';
import 'data/purchase_repository.dart';

/// The people of [workspaceId] who are active and have a login, with the rights they hold now, and its two amounts.
Future<DemoDecisionFacts> demoDecisionFacts(Ref ref, String workspaceId) async {
  // every repository is taken before the first wait: the provider may be built again meanwhile
  final spaces = ref.read(workspaceRepositoryProvider);
  final roleBook = ref.read(workspaceRolesRepositoryProvider);
  final settingsBook = ref.read(settingsRepositoryProvider);
  final now = switch (ref.read(eventRepositoryProvider)) {
    final FakeEventRepository events => events.now(),
    _ => DateTime.now(),
  };
  final workspace = await ref.read(currentWorkspaceProvider.future);
  final members = await spaces.fetchMembers(workspaceId);
  final names = await spaces.fetchMemberNames(workspaceId);
  final roles = await roleBook.fetchRoles(workspaceId);
  final assigned = await roleBook.fetchAssignments(workspaceId);
  final settings = await settingsBook.load(workspaceId);
  int units(String key) => (settings.effective[key] as num?)?.toInt() ?? 0;
  return (
    people: [
      for (final m in members)
        if (!m.isManaged)
          (
            id: m.id,
            name: names[m.id] ?? '',
            rights: {
              for (final p in effectivePermissions(
                m,
                workspace,
                custom: {
                  for (final r in rolesHeldBy(m.id, roles, assigned))
                    if (r.active) ...r.permissions,
                },
              ))
                p.wireName,
            },
          ),
    ],
    limitUnits: units('purchase.single_approval_below_units'),
    checkerUnits: units('purchase.payment_checker_from_units'),
    settingsOn:
        workspace != null &&
        effectiveFeatures(resolveEnabledFeatures(workspace.featureFlags)).contains(WorkspaceFeature.configurableSettings),
    now: now,
  );
}

/// Leaves the entry of a decision [actorId] took alone in the open business's activity log, as the server does.
void demoRecordSoleDecision(Ref ref, String actorId, DemoSoleRecord record) {
  final log = ref.read(eventRepositoryProvider);
  if (log is! FakeEventRepository) return;
  log.events.add(
    WorkspaceEvent(
      id: 'sole-${log.events.length + 1}',
      workspaceId: log.workspaceId,
      type: EventType.soleDecision,
      action: EventAction.created,
      actorMemberId: actorId,
      subjectMemberId: actorId,
      payload: {
        'what': record.what.wire,
        'amount_cents': record.amountCents,
        'currency': record.currency,
        'purchase_id': record.purchaseId,
        'reference': record.reference,
      },
      status: EventStatus.applied,
      createdAt: log.now(),
    ),
  );
}
